#!/usr/bin/env bash
set -euo pipefail

root=${1:?qualification root is required}
fpc=${2:?current compiler path is required}
cfg=${3:?current compiler test config path is required}
mm=${4:?bundled memory-manager source is required}
seed=${5:-5579800982869324342}
tool_dir=$(cd "$(dirname "$0")" && pwd)
src=$(cd "$tool_dir/../../tests/memory" && pwd)
perf_common=$(cd "$tool_dir/../../../performance/common" && pwd)
mm=$(realpath "$mm")
mm_dir=$(dirname "$mm")
build=$root/build
results=$root/results

if [[ -e "$build" || -e "$results" || -e "$root/EVIDENCE.sha256" ]]; then
  echo "qualification root already contains results: $root" >&2
  exit 2
fi
mkdir -p "$build" "$results"
mkdir -p "$root/toolchain"
cp "$fpc" "$root/toolchain/fpc-exact"
cp "$cfg" "$root/toolchain/moon-base.cfg"
# Standalone allocator probes use the ordinary compiler/RTL config, without
# the product-only MM link contract.
cp "$cfg" "$root/toolchain/fpc-lab.cfg"
lab_cfg=$root/toolchain/fpc-lab.cfg

compile_test() {
  local profile=$1
  local name=$2
  local source=$3
  shift 3
  local out=$build/$name
  local profile_args=()
  case "$profile" in
    product)
      profile_args=(
        -dMOONBOT_MM_PROFILE_REQUIRED -dFPCMM_BOOSTER -dFPCMM_MOONSHARD
      )
      ;;
    standalone)
      profile_args=(
        -dMOONCOMPILER_VANILLA_RUNTIME
        -uMOONBOT_MM_PROFILE_REQUIRED -uFPCMM_BOOSTER -uFPCMM_MOONSHARD
      )
      ;;
    server)
      profile_args=(
        -dMOONCOMPILER_VANILLA_RUNTIME -dFPCMM_SERVER
        -uMOONBOT_MM_PROFILE_REQUIRED -uFPCMM_BOOSTER -uFPCMM_MOONSHARD
      )
      ;;
    booster)
      profile_args=(
        -dMOONCOMPILER_VANILLA_RUNTIME -dFPCMM_BOOSTER
        -uMOONBOT_MM_PROFILE_REQUIRED -uFPCMM_MOONSHARD
      )
      ;;
    *)
      echo "invalid MM test profile: $profile" >&2
      exit 2
      ;;
  esac
  mkdir -p "$out/units"
  "$fpc" -n "@$lab_cfg" -B -O3 -gl \
    "${profile_args[@]}" \
    "--pinned-unit=mormot.core.fpcx64mm=$mm" \
    -Fu"$src" -Fu"$mm_dir" -FU"$out/units" -FE"$out" -o"$name" \
    "$@" "$src/$source" >"$out/build.log" 2>&1
  sha256sum "$out/$name" "$src/$source" \
    "$mm" >"$out/INPUTS.sha256"
}

run_one() {
  local name=$1
  shift
  local out=$results/$name
  mkdir -p "$out"
  set +e
  /usr/bin/time -v -o "$out/run.time" timeout 480s "$@" \
    >"$out/run.log" 2>&1
  local status=$?
  set -e
  printf '%s\n' "$status" >"$out/run.status"
  return "$status"
}

repeat_test() {
  local name=$1
  local binary=$2
  local out=$results/$name-100
  "$(dirname "$0")/run_historical_repeats.sh" \
    "$binary" "$out" 100 4 ignored 0 60
  grep -qx 'passed=100' "$out/SUMMARY.txt"
  grep -qx 'failed=0' "$out/SUMMARY.txt"
  test ! -s "$out/FAILURES"
}

compile_test standalone small-pool-finalize memory_small_pool_last_free_finalize.dpr \
  -dFPCMM_STANDALONE -dFPCMM_MEDIUMLASTFREE_TEST
compile_test standalone medium-finalize memory_medium_last_free_finalize.dpr \
  -dFPCMM_STANDALONE -dFPCMM_MEDIUMLASTFREE_TEST
compile_test standalone small-finalize memory_small_last_free_finalize.dpr \
  -dFPCMM_STANDALONE -dFPCMM_SMALLLASTFREE_TEST
compile_test product small-pool-leak-report memory_small_pool_last_free_finalize.dpr \
  -dFPCMM_REPORTMEMORYLEAKS -dFPCMM_MEDIUMLASTFREE_TEST
compile_test product memory-large-boundary memory_large_boundary.dpr
compile_test product memory-status memory_status.dpr
compile_test standalone memory-small-pool-default memory_hot_small_pool.dpr \
  -dFPCMM_SMALLPOOL_REUSE_TEST
compile_test server memory-small-pool-server memory_hot_small_pool.dpr \
  -dFPCMM_SMALLPOOL_REUSE_TEST
compile_test booster memory-small-pool-booster memory_hot_small_pool.dpr \
  -dFPCMM_SMALLPOOL_REUSE_TEST
compile_test product memory-small-pool-product memory_hot_small_pool.dpr \
  -dFPCMM_SMALLPOOL_REUSE_TEST
compile_test server memory-zero-copy-server memory_zero_copy_contract.dpr \
  -dFPCMM_ERMSFILL_TEST
compile_test product memory-zero-copy-product memory_zero_copy_contract.dpr \
  -dFPCMM_ERMSFILL_TEST
compile_test product memory-mega memory_mega.dpr
compile_test product memory-massive memory_massive.dpr \
  -Fu"$perf_common" -dFPCMM_SMALLLASTFREE_TEST -dFPCMM_MEDIUMLASTFREE_TEST
compile_test product memory-massive-diagnostic memory_massive.dpr \
  -Fu"$perf_common" -dFPCMM_SMALLLASTFREE_TEST -dFPCMM_MEDIUMLASTFREE_TEST \
  -dFPCX64MM_DIAGNOSTIC -dFPCX64MM_DIAGNOSTIC_LARGE
compile_test product memory-chaos memory_chaos.dpr
compile_test product memory-chaos-diagnostic memory_chaos.dpr \
  -dFPCX64MM_DIAGNOSTIC -dFPCX64MM_DIAGNOSTIC_LARGE
compile_test product memory-mm-diagnostic memory_mm_diagnostic.dpr \
  -dFPCX64MM_DIAGNOSTIC -dFPCMM_SMALLLASTFREE_TEST \
  -dFPCMM_MEDIUMLASTFREE_TEST
compile_test product memory-small-pool-diagnostic memory_deferred_small_pool_diagnostic.dpr \
  -dFPCX64MM_DIAGNOSTIC -dFPCMM_SMALLLASTFREE_TEST \
  -dFPCMM_MEDIUMLASTFREE_TEST

repeat_test small-pool-finalize \
  "$build/small-pool-finalize/small-pool-finalize"
repeat_test medium-finalize "$build/medium-finalize/medium-finalize"
repeat_test small-finalize "$build/small-finalize/small-finalize"

run_one small-pool-leak-report \
  "$build/small-pool-leak-report/small-pool-leak-report"
grep -q 'SMALL_POOL_LAST_FREE_REPORT_PENDING' \
  "$results/small-pool-leak-report/run.log"
test "$(grep -c '^FPCMM_REPORTMEMORYLEAKS_DONE$' \
  "$results/small-pool-leak-report/run.log")" -eq 1
if grep -q 'medium block leak' "$results/small-pool-leak-report/run.log"; then
  echo 'pending small pool was falsely reported as a medium leak' >&2
  exit 1
fi
run_one memory-large-boundary \
  "$build/memory-large-boundary/memory-large-boundary"
grep -q 'MEMORY_LARGE_BOUNDARY_PASS' \
  "$results/memory-large-boundary/run.log"
run_one memory-status "$build/memory-status/memory-status"
grep -q 'MEMORY_STATUS_PASS' "$results/memory-status/run.log"
run_one memory-warm-heap python3 "$tool_dir/../../../memory-manager/warm_heap/check.py" \
  --compiler "$fpc" --config "$lab_cfg" --mm "$mm"
for profile in default server booster product; do
  run_one "memory-small-pool-$profile" \
    "$build/memory-small-pool-$profile/memory-small-pool-$profile"
  grep -q 'MEMORY_HOT_SMALL_POOL_PASS' \
    "$results/memory-small-pool-$profile/run.log"
done
for profile in server product; do
  run_one "memory-zero-copy-$profile" \
    "$build/memory-zero-copy-$profile/memory-zero-copy-$profile"
  grep -q 'MEMORY_ZERO_COPY_CONTRACT_PASS' \
    "$results/memory-zero-copy-$profile/run.log"
done
pooldiag=$build/memory-small-pool-diagnostic/memory-small-pool-diagnostic
run_one diagnostic-small-pool-healthy "$pooldiag" healthy
grep -q 'DEFERRED_SMALL_POOL_DIAGNOSTIC_PASS' \
  "$results/diagnostic-small-pool-healthy/run.log"
run_one diagnostic-small-pool-compact "$pooldiag" compact
grep -q 'COMPACT_DEFERRED_POOL_PASS' "$results/diagnostic-small-pool-compact/run.log"
for mode in owner header size nonempty chain cycle interior; do
  if run_one "diagnostic-small-pool-$mode" "$pooldiag" "$mode"; then
    echo "small-pool diagnostic accepted corruption: $mode" >&2
    exit 1
  fi
  test "$(cat "$results/diagnostic-small-pool-$mode/run.status")" = 218
  operation=medium-last-free-small-pool
  case "$mode" in
    chain) operation=medium-last-free-access ;;
    cycle) operation=medium-last-free-cycle ;;
  esac
  grep -q "^FPCX64MM_DIAGNOSTIC first-violation operation=$operation " \
    "$results/diagnostic-small-pool-$mode/run.log"
done
run_one memory-mega-full "$build/memory-mega/memory-mega" full "$seed"
grep -q 'MEMORY_MEGA_PASS' "$results/memory-mega-full/run.log"
run_one memory-massive-quick \
  "$build/memory-massive/memory-massive" quick "$seed"
grep -q 'MEMORY_MASSIVE_PASS' "$results/memory-massive-quick/run.log"
run_one memory-massive-diagnostic-quick \
  "$build/memory-massive-diagnostic/memory-massive-diagnostic" quick "$seed"
grep -q 'MEMORY_MASSIVE_PASS' \
  "$results/memory-massive-diagnostic-quick/run.log"
grep -Eq 'FPCX64MM_DIAGNOSTIC verify live=0 large=0 small-pending=[0-9]+ medium-pending=[0-9]+' \
  "$results/memory-massive-diagnostic-quick/run.log"
run_one memory-chaos-release "$build/memory-chaos/memory-chaos" \
  all "$seed" 5 8
grep -q 'CHAOS_PASS' "$results/memory-chaos-release/run.log"
run_one memory-chaos-diagnostic \
  "$build/memory-chaos-diagnostic/memory-chaos-diagnostic" \
  all "$seed" 5 8
grep -q 'CHAOS_PASS' "$results/memory-chaos-diagnostic/run.log"
grep -q 'FPCX64MM_DIAGNOSTIC verify live=0 large=0 small-pending=0 medium-pending=0' \
  "$results/memory-chaos-diagnostic/run.log"

diag=$build/memory-mm-diagnostic/memory-mm-diagnostic
for mode in healthy leak; do
  run_one "diagnostic-$mode" "$diag" "$mode"
done
grep -q 'MEMORY_MM_DIAGNOSTIC_PASS healthy' \
  "$results/diagnostic-healthy/run.log"
grep -q 'FPCX64MM_DIAGNOSTIC tagged-live' \
  "$results/diagnostic-leak/run.log"
for mode in doublefree size foreign owner guardlink queue mediumqueue worker; do
  if run_one "diagnostic-$mode" "$diag" "$mode"; then
    echo "diagnostic negative mode unexpectedly returned zero: $mode" >&2
    exit 1
  fi
  test "$(cat "$results/diagnostic-$mode/run.status")" = 218
  grep -q 'FPCX64MM_DIAGNOSTIC first-violation' \
    "$results/diagnostic-$mode/run.log"
done

{
  printf 'captured_utc=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  uname -a
  printf 'compiler_version=%s\n' "$("$fpc" -iV)"
  printf 'compiler_target_cpu=%s\n' "$("$fpc" -iTP)"
  printf 'compiler_target_os=%s\n' "$("$fpc" -iTO)"
  printf 'nproc=%s\n' "$(nproc)"
  printf 'page_size=%s\n' "$(getconf PAGESIZE)"
  lscpu
  printf '\nmeminfo\n'
  cat /proc/meminfo
  printf '\nvm_settings\n'
  for setting in /proc/sys/vm/overcommit_memory \
    /proc/sys/vm/overcommit_ratio \
    /sys/kernel/mm/transparent_hugepage/enabled; do
    printf '%s=' "$setting"
    cat "$setting"
  done
} >"$root/PROVENANCE.txt"

(
  cd "$root"
  sha256sum toolchain/fpc-exact toolchain/moon-base.cfg toolchain/fpc-lab.cfg
) >"$root/TOOLCHAIN.sha256"
printf 'CURRENT_MM_QUALIFICATION_PASS\n' >"$root/SUMMARY.txt"
(
  cd "$root"
  find . -type f ! -name EVIDENCE.sha256 -print0 | sort -z | \
    xargs -0 sha256sum
) >"$root/EVIDENCE.sha256"
cat "$root/SUMMARY.txt"
