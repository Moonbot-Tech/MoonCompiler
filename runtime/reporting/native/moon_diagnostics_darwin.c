/* Native support for Moon.Diagnostics on Apple silicon. Only sample threads
   returned by task_threads for this process. All Mach rights stay borrowed
   until the caller has finished the report, including any error path. */
#include <execinfo.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <pthread.h>
#include <stdint.h>
#include <sys/ucontext.h>
#include <time.h>

uint64_t moon_time_ns(void) {
    return clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
}

uint64_t moon_thread_id(void) {
    uint64_t id = 0;
    pthread_threadid_np(NULL, &id);
    return id;
}

thread_array_t moon_threads(unsigned *count) {
    thread_array_t ports = NULL;
    if (task_threads(mach_task_self(), &ports, count) != KERN_SUCCESS)
        return NULL;
    return ports;
}

void moon_release_threads(thread_array_t ports, unsigned count) {
    if (!ports) return;
    for (unsigned i = 0; i < count; ++i)
        mach_port_deallocate(mach_task_self(), ports[i]);
    vm_deallocate(mach_task_self(), (vm_address_t)ports, count * sizeof(*ports));
}

static size_t copy_stack(uintptr_t addr, void *out, size_t len) {
    mach_vm_size_t copied = 0;
    return mach_vm_read_overwrite(mach_task_self(), addr, len,
        (mach_vm_address_t)out, &copied) == KERN_SUCCESS ? copied : 0;
}

int moon_sample_thread(thread_t port, uint64_t *tid, uintptr_t *pc, int capacity,
                       int *status) {
    thread_identifier_info_data_t id;
    mach_msg_type_number_t count = THREAD_IDENTIFIER_INFO_COUNT;
    if (thread_info(port, THREAD_IDENTIFIER_INFO, (thread_info_t)&id, &count) != KERN_SUCCESS)
        return 0;
    *tid = id.thread_id;
    if (port == pthread_mach_thread_np(pthread_self())) {
        int n = backtrace((void **)pc, capacity);
        if (n == capacity) *status = 1;
        return n;
    }

    arm_thread_state64_t state;
    count = ARM_THREAD_STATE64_COUNT;
    int n = 0;
    if (thread_suspend(port) != KERN_SUCCESS) return 0;
    /* No heap use, callbacks, locks, or symbol lookup while suspended. */
    if (thread_get_state(port, ARM_THREAD_STATE64, (thread_state_t)&state, &count) == KERN_SUCCESS) {
        uintptr_t frame = arm_thread_state64_get_fp(state);
        pc[n++] = arm_thread_state64_get_pc(state);
        while (frame && n < capacity) {
            uintptr_t pair[2];
            if ((frame & 15) || copy_stack(frame, pair, sizeof pair) != sizeof pair ||
                (pair[0] && pair[0] <= frame)) {
                *status = 2;
                break;
            }
            if (!pair[1]) break;
            pc[n++] = (uintptr_t)__builtin_extract_return_addr((void *)pair[1]);
            frame = pair[0];
        }
        if (frame && n == capacity) *status = 1;
    }
    thread_resume(port);
    return n;
}

size_t moon_fault_state(const ucontext_t *ctx, uint64_t *r, void *stack, size_t len) {
    const mcontext_t m = ctx->uc_mcontext;
    const arm_thread_state64_t *s = &m->__ss;
    for (int i = 0; i < 29; ++i) r[i] = s->__x[i];
    r[29] = arm_thread_state64_get_fp(*s);
    r[30] = arm_thread_state64_get_lr(*s);
    r[31] = arm_thread_state64_get_sp(*s);
    r[32] = arm_thread_state64_get_pc(*s);
    r[33] = s->__cpsr;
    r[34] = m->__es.__far;
    r[35] = m->__es.__esr;
    r[36] = m->__ns.__fpsr;
    r[37] = m->__ns.__fpcr;
    return copy_stack(r[31], stack, len);
}
