#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! "$1" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "usage: scripts/run_rtl_api_surface_gate.sh run-id" >&2
  exit 2
fi

suite_root=$(cd "$(dirname "$0")/.." && pwd)
compiler_root=$(cd "$suite_root/../.." && pwd)
source_root="$suite_root/tests/rtl-api"
run="$suite_root/results/runs/$1/rtl-api-surface"

[[ ! -e "$run" ]] || {
  echo "run already exists: $run" >&2
  exit 1
}
mkdir -p "$run"
toolchain="$compiler_root/toolchain"
mm="$compiler_root/runtime/mm/mormot.core.fpcx64mm.pas"
suffix=so
if [[ $(uname -sm) == "Darwin arm64" ]]; then
  toolchain=${MOONBOT_TOOLCHAIN:-$toolchain}
  mm="$toolchain/runtime/mm/mormot.core.fpcx64mm.pas"
  suffix=dylib
fi
failure_log="$run/freetype-abi.log"
trap 'status=$?
  echo "RTL_API_SURFACE_GATE_FAILED exit=$status log=$failure_log" >&2
  if [[ -f "$failure_log" ]]; then tail -n 80 "$failure_log" >&2; fi
  exit "$status"' ERR
check_tls_lifetime() {
  cc -std=c11 -Wall -Wextra -Werror -pthread "$source_root/tls_lifetime_host.c" -ldl -o "$run/tls-lifetime-host"
  for profile in debug release; do
    profile_dir="$run/tls-lifetime/$profile"
    mkdir -p "$profile_dir"
    options=(-B "-Fu$source_root" "-FU$profile_dir" "-FE$profile_dir" -otls_lifetime_fixture.$suffix)
    if [[ "$profile" == release ]]; then options+=(-dRELEASE); fi
    failure_log="$profile_dir/compile.log"
    "$toolchain/bin/fpc" "${options[@]}" "$source_root/tls_lifetime_fixture.dpr" >"$failure_log" 2>&1
    failure_log="$profile_dir/run.log"
    timeout 30 "$run/tls-lifetime-host" "$profile_dir/tls_lifetime_fixture.$suffix" >"$failure_log" 2>&1
    grep -qx TLS_LIBRARY_LIFETIME_OK "$failure_log"
  done
  echo 'TLS_LIBRARY_LIFETIME_GATE_OK profiles=2'
}

if [[ $suffix == so ]]; then
  cc -std=c11 -I/usr/include/freetype2 "$source_root/freetype_abi_oracle.c" -o "$run/freetype-abi"
  "$run/freetype-abi" >"$run/freetype-abi.log"
  grep -qx FREETYPE_C_ABI_OK "$run/freetype-abi.log"
  check_tls_lifetime
  cc -std=c11 -Wall -Wextra -Werror -shared -fPIC "$source_root/zone_clock_fault.c" -ldl -o "$run/zone-clock-fault.so"
  for profile in debug release; do
    profile_dir="$run/zone-cache/$profile"
    mkdir -p "$profile_dir"
    options=(-B "-Fi$compiler_root/rtl/unix" "-FU$profile_dir" "-FE$profile_dir")
    if [[ "$profile" == release ]]; then options+=(-dRELEASE); fi
    failure_log="$profile_dir/compile.log"
    "$toolchain/bin/fpc" "${options[@]}" "$source_root/zone_cache_contracts.dpr" >"$failure_log" 2>&1
    failure_log="$profile_dir/run.log"
    timeout 30 env LD_PRELOAD="$run/zone-clock-fault.so" MOON_ZONE_FAULT_SHIM=1 "$profile_dir/zone_cache_contracts" >"$failure_log" 2>&1
    grep -qx ZONE_CACHE_CONTRACTS_OK "$failure_log"
  done
  echo 'ZONE_CACHE_GATE_OK profiles=2'

  cc -std=c11 -Wall -Wextra -Werror -shared -fPIC -pthread "$source_root/thread_wait_tls.c" -o "$run/thread-wait-tls.so"
  cc -std=c11 -Wall -Wextra -Werror -shared -fPIC "$source_root/thread_wait_fault.c" -ldl -o "$run/thread-wait-fault.so"
  cc -std=c11 -Wall -Wextra -Werror -shared -fPIC "$source_root/cwstring_iconv_counter.c" -ldl -o "$run/cwstring-iconv-counter.so"
  export MOON_WAIT_TLS_HELPER="$run/thread-wait-tls.so"
  export MOON_WAIT_FAULT_HELPER="$run/thread-wait-fault.so"
else
  echo "LINUX_ONLY LD_PRELOAD probes, system FreeType and Linux zone cache"
  cc -std=c11 -Wall -Wextra -Werror -dynamiclib -pthread "$source_root/thread_wait_tls.c" -o "$run/thread-wait-tls.dylib"
  export MOON_WAIT_TLS_HELPER="$run/thread-wait-tls.dylib"
fi

cases=0
executions=0

for case_name in cwstring_utf8_contracts thread_wait_contracts rtl_api_release231_contracts rtl_api_freetype_contracts rtl_api_portability_contracts rtl_api_regex_contracts rtl_api_posix_contracts rtl_api_compiler_identity rtl_api_threading_contracts thread_priority_best_effort queue244_assignment_contracts queue244_notification_contracts rtl_api_url_async_contracts rtl_api_json_builder_contracts rtl_api_release21_contracts rtl_api_timezone_provider_contracts rtl_api_surface rtl_api_stringbuilder_contracts \
    rtl_api_variant_dictionary_contracts rtl_api_bcd_value_contracts rtl_api_encoding_contracts rtl_api_utf8_decode_contracts rtl_api_datetime_unix_contracts rtl_api_sorted_find_contracts \
    rtl_api_queue_contracts rtl_api_dictionary_capacity_contracts rtl_api_comparer_factory_contracts \
    rtl_api_text_operations_contracts rtl_api_dictionary_scan_contracts rtl_api_unicode_copy_contracts shortstring_publication rtl_api_array_copy \
    rtl_api_dynarray_managed_contracts rtl_api_fphttp_nodelay rtl_api_fphttp_overload_response; do
  if [[ "$case_name" == cwstring_utf8_contracts ]]; then
    expected=CWSTRING_UTF8_CONTRACTS_OK
  elif [[ "$case_name" == thread_wait_contracts ]]; then
    expected=THREAD_WAIT_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_release231_contracts ]]; then
    expected=RTL_API_RELEASE231_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_freetype_contracts ]]; then
    expected=RTL_API_FREETYPE_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_portability_contracts ]]; then
    expected=RTL_API_PORTABILITY_PASS
  elif [[ "$case_name" == rtl_api_regex_contracts ]]; then
    expected=RTL_API_REGEX_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_posix_contracts ]]; then
    expected=RTL_API_POSIX_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_compiler_identity ]]; then
    expected=RTL_API_COMPILER_IDENTITY_OK
  elif [[ "$case_name" == rtl_api_threading_contracts ]]; then
    expected=RTL_API_THREADING_CONTRACTS_OK
  elif [[ "$case_name" == thread_priority_best_effort ]]; then
    expected=THREAD_PRIORITY_BEST_EFFORT_OK
  elif [[ "$case_name" == queue244_assignment_contracts ]]; then
    expected=QUEUE244_ASSIGNMENT_CONTRACTS_OK
  elif [[ "$case_name" == queue244_notification_contracts ]]; then
    expected=QUEUE244_NOTIFICATION_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_url_async_contracts ]]; then
    expected=RTL_API_URL_ASYNC_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_json_builder_contracts ]]; then
    expected=RTL_API_JSON_BUILDER_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_release21_contracts ]]; then
    expected=RTL_API_RELEASE21_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_timezone_provider_contracts ]]; then
    expected=RTL_API_TIMEZONE_PROVIDER_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_surface ]]; then
    expected=RTL_API_SURFACE_OK
  elif [[ "$case_name" == rtl_api_stringbuilder_contracts ]]; then
    expected=RTL_API_STRINGBUILDER_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_variant_dictionary_contracts ]]; then
    expected=RTL_API_VARIANT_DICTIONARY_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_bcd_value_contracts ]]; then
    expected=RTL_API_BCD_VALUE_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_sorted_find_contracts ]]; then
    expected=RTL_API_SORTED_FIND_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_encoding_contracts ]]; then
    expected=RTL_API_ENCODING_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_utf8_decode_contracts ]]; then
    expected=RTL_API_UTF8_DECODE_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_datetime_unix_contracts ]]; then
    expected=RTL_API_DATETIME_UNIX_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_queue_contracts ]]; then
    expected=RTL_API_QUEUE_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_dictionary_capacity_contracts ]]; then
    expected=RTL_API_DICTIONARY_CAPACITY_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_comparer_factory_contracts ]]; then
    expected=RTL_API_COMPARER_FACTORY_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_text_operations_contracts ]]; then
    expected=RTL_API_TEXT_OPERATIONS_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_dictionary_scan_contracts ]]; then
    expected=RTL_API_DICTIONARY_SCAN_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_dynarray_managed_contracts ]]; then
    expected=RTL_API_DYNARRAY_MANAGED_CONTRACTS_OK
  elif [[ "$case_name" == rtl_api_unicode_copy_contracts ]]; then
    expected=RTL_API_UNICODE_COPY_CONTRACTS_OK
  elif [[ "$case_name" == shortstring_publication ]]; then
    expected=SHORTSTRING_PUBLICATION_OK
  elif [[ "$case_name" == rtl_api_array_copy ]]; then
    expected=RTL_API_ARRAY_COPY_OK
  elif [[ "$case_name" == rtl_api_fphttp_nodelay ]]; then
    expected=RTL_API_FPHTTP_NODELAY_OK
  else
    expected=RTL_API_FPHTTP_OVERLOAD_RESPONSE_OK
  fi
  cases=$((cases + 1))
  profiles=(debug release)
  if [[ "$case_name" == rtl_api_dynarray_managed_contracts || "$case_name" == rtl_api_regex_contracts || "$case_name" == cwstring_utf8_contracts ]]; then
    profiles+=(diagnostic-release)
  fi
  for profile in "${profiles[@]}"; do
    executions=$((executions + 1))
    profile_dir="$run/$case_name/$profile"
    mkdir -p "$profile_dir"
    project="$profile_dir/$case_name.dpr"
    cp "$source_root/$case_name.dpr" "$project"
    build_options=(-B "-Fi$source_root" "-FU$profile_dir" "-FE$profile_dir")
    if [[ "$case_name" == queue244_* ]]; then build_options+=("-Fu$source_root"); fi
    if [[ "$profile" != debug ]]; then
      build_options+=(-dRELEASE)
    fi
    if [[ "$profile" == diagnostic-release ]]; then
      build_options+=(-dFPCX64MM_DIAGNOSTIC)
    fi
    if [[ "$case_name" == rtl_api_freetype_contracts ]]; then
      for kind in good incomplete tail; do
        fixture_options=(-std=c11 -Wall -Wextra -Werror -shared -fPIC)
        if [[ "$kind" == incomplete ]]; then
          fixture_options+=(-DMISSING_FREETYPE_EXPORT)
        fi
        if [[ "$kind" == tail ]]; then
          fixture_options+=(-DMISSING_FREETYPE_TAIL)
        fi
        failure_log="$profile_dir/$kind-compile.log"
        cc "${fixture_options[@]}" "$source_root/moon_freetype_fixture.c" \
          -o "$profile_dir/moon-freetype-$kind.$suffix" >"$failure_log" 2>&1
      done
    fi
    failure_log="$profile_dir/compile.log"
    "$toolchain/bin/fpc" "${build_options[@]}" "$project" >"$failure_log" 2>&1
    failure_log="$profile_dir/run.log"
    timeout 30 "$profile_dir/$case_name" \
      >"$failure_log" 2>&1
    grep -qx "$expected" "$profile_dir/run.log"
    if [[ $suffix == so && "$case_name" == cwstring_utf8_contracts ]]; then
      failure_log="$profile_dir/native-converters.log"
      timeout 30 env LC_ALL=C.UTF-8 LD_PRELOAD="$run/cwstring-iconv-counter.so" \
        "$profile_dir/$case_name" --threads >"$failure_log" 2>&1
      grep -qx CWSTRING_UTF8_CONTRACTS_OK "$failure_log"
      grep -qx CWSTRING_UTF8_THREAD_ICONV_OPENS=0 "$failure_log"
    fi
    if [[ $suffix == so && "$case_name" == thread_wait_contracts ]]; then
      failure_log="$profile_dir/fallback.log"
      timeout 30 env LD_PRELOAD="$run/thread-wait-fault.so" MOON_WAIT_FAULT=fallback \
        "$profile_dir/$case_name" >"$failure_log" 2>&1
      grep -qx THREAD_WAIT_CONTRACTS_OK "$failure_log"
      failure_log="$profile_dir/errors-compile.log"
      "$toolchain/bin/fpc" "${build_options[@]}" "$source_root/thread_wait_errors.dpr" >"$failure_log" 2>&1
      for mode in native-error no-provider clock-error; do
        failure_log="$profile_dir/$mode.log"
        timeout 30 env LD_PRELOAD="$run/thread-wait-fault.so" MOON_WAIT_FAULT="$mode" \
          "$profile_dir/thread_wait_errors" >"$failure_log" 2>&1
        grep -qx THREAD_WAIT_ERRORS_OK "$failure_log"
      done
    fi
    if [[ "$profile" == diagnostic-release ]]; then
      grep -q '^FPCX64MM_DIAGNOSTIC live-blocks=0 ' "$profile_dir/run.log"
    fi
  done
done

if [[ $suffix == dylib ]]; then
  check_tls_lifetime
fi

{
  sha256sum "$source_root/rtl_api_release231_contracts.dpr" \
    "$source_root/tls_lifetime_host.c" "$source_root/tls_lifetime_fixture.dpr" \
    "$source_root/tls_lifetime_fixture_unit.pas" \
    "$source_root/rtl_api_freetype_contracts.dpr" "$source_root/moon_freetype_fixture.c" \
    "$source_root/freetype_abi_oracle.c"
  sha256sum "$source_root/rtl_api_portability_contracts.dpr"
  sha256sum "$source_root/rtl_api_regex_contracts.dpr"
  sha256sum "$source_root/rtl_api_posix_contracts.dpr"
  sha256sum "$source_root/rtl_api_compiler_identity.dpr"
  sha256sum "$source_root/zone_cache_contracts.dpr" "$source_root/zone_clock_fault.c" \
    "$compiler_root/rtl/unix/zonecalendar.inc"
  sha256sum "$source_root/rtl_api_url_async_contracts.dpr" "$source_root/rtl_api_surface.dpr" \
    "$source_root/thread_wait_contracts.dpr" \
    "$source_root/thread_wait_errors.dpr" \
    "$source_root/thread_wait_tls.c" \
    "$source_root/thread_wait_fault.c" \
    "$source_root/rtl_api_threading_contracts.dpr" \
    "$source_root/thread_priority_best_effort.dpr" \
    "$source_root/queue244_assignment_contracts.dpr" \
    "$source_root/queue244_notification_contracts.dpr" \
    "$source_root/queue244hooks.pas" \
    "$source_root/rtl_api_json_builder_contracts.dpr" \
    "$source_root/rtl_api_release21_contracts.dpr" \
    "$source_root/rtl_api_timezone_provider_contracts.dpr" \
    "$source_root/rtl_api_stringbuilder_contracts.dpr" \
    "$source_root/rtl_api_variant_dictionary_contracts.dpr" \
    "$source_root/rtl_api_bcd_value_contracts.dpr" \
    "$source_root/rtl_api_encoding_contracts.dpr" \
    "$source_root/cwstring_utf8_contracts.dpr" \
    "$source_root/cwstring_iconv_counter.c" \
    "$source_root/rtl_api_utf8_decode_contracts.dpr" \
    "$source_root/rtl_api_datetime_unix_contracts.dpr" \
    "$source_root/rtl_api_sorted_find_contracts.dpr" \
    "$source_root/rtl_api_queue_contracts.dpr" \
    "$source_root/rtl_api_dictionary_capacity_contracts.dpr" \
    "$source_root/rtl_api_comparer_factory_contracts.dpr" \
    "$source_root/rtl_api_text_operations_contracts.dpr" \
    "$source_root/rtl_api_text_guard.inc" \
    "$source_root/rtl_api_dictionary_scan_contracts.dpr" \
    "$source_root/rtl_api_dynarray_managed_contracts.dpr" \
    "$source_root/rtl_api_unicode_copy_contracts.dpr" \
    "$source_root/shortstring_publication.dpr" \
    "$source_root/rtl_api_array_copy.dpr" \
    "$source_root/rtl_api_fphttp_nodelay.dpr" \
    "$source_root/rtl_api_fphttp_overload_response.dpr" \
    "$mm" \
    "$toolchain/bin/fpc" \
    "$toolchain/etc/fpc.cfg" \
    "$toolchain/etc/moon-base.cfg"
  find "$run" -type f ! -name SHA256SUMS -print0 |
    sort -z | xargs -0 -r sha256sum
} >"$run/SHA256SUMS"

echo "RTL_API_SURFACE_GATE_OK cases=$cases executions=$executions"
