#!/usr/bin/env python3
"""Semantic oracles from the optimizer gates, independent of x86 listing checks."""
from pathlib import Path
import sys
import tempfile
from native_suite import ROOT, build, run

CASES = (
    ('block-locals/block_locals.dpr', 'BLOCK_LOCALS_PASS'),
    ('case-storage/case_stream_bool.dpr', 'CASE_STREAM_BOOL_PASS'),
    ('const-register/const_register.dpr', 'CONST_REGISTER_PASS'),
    ('constructors/contract.dpr', 'CONSTRUCTOR_STAGE2_PASS'),
    ('consttemp-lifetime/consttemp_minimal.dpr', 'CONSTTEMP_PASS'),
    ('consttemp-lifetime/consttemp_ppu.dpr', 'CONSTTEMP_PASS'),
    ('f2/exact_semantic.dpr', 'EXACT-LICM:PASS'),
    ('f2/integer_pressure.dpr', 'INTEGER-PRESSURE:PASS'),
    ('f2/licm_semantic.dpr', 'F2-LICM:PASS'),
    ('f3/flow_semantic.dpr', 'F3-MFACTS:PASS'),
    ('f4/seh_regvar_semantic.dpr', 'SEHREGVAR:PASS'),
    ('f5/address_gvn_semantic.dpr', 'ADDRESSGVN:PASS'),
    ('fold-guards/fold_guards.dpr', 'FOLD_GUARDS_PASS'),
    ('getter-borrow/aggregate_sizes.dpr', 'AGGREGATE_SIZES_PASS'),
    ('getter-borrow/getter_borrow.dpr', 'GETTER_BORROW_PASS'),
    ('memory-order/memory_order_shapes.dpr', 'MEMORY_ORDER_SHAPES_PASS'),
    ('nested-local/nested_local.dpr', 'NESTED_LOCAL_PASS'),
    ('operand-forms/operand_forms.dpr', 'OPERAND_FORMS_PASS'),
    ('placement/code_alignment_semantic.dpr', 'CODEALIGN:PASS'),
    ('real-folds/real_folds.dpr', 'REAL_FOLDS_PASS'),
    ('record-fields/record_fields.dpr', 'RECORD_FIELDS_PASS'),
    ('shl-lea/shl_lea_scale.dpr', 'SHL_LEA_SCALE_OK'),
    ('sqr-fold/sqr_fold.dpr', 'SQR_FOLD_PASS'),
    ('tail-forwarding/tail_directives.dpr', 'TAIL_DIRECTIVES_PASS'),
    ('tail-forwarding/tail_semantic.dpr', 'TAIL_SEMANTIC_PASS'),
    ('try-nested/try_nested.dpr', 'TRY_NESTED_PASS'),
    ('value-in-register/value_in_register.dpr', 'VALUE_IN_REGISTER_PASS'),
    ('value-relations/relation_semantic.dpr', 'RELATION-SEMANTIC:PASS'),
)


def main(compiler):
    failed = []
    with tempfile.TemporaryDirectory(prefix='arm-optimizer-') as tmp:
        for name, marker in CASES:
            source = ROOT / 'qualification/optimizer-core' / name
            for opt in ('-O-', '-O3'):
                out = Path(tmp) / (source.stem + opt)
                try:
                    exe = build(out, compiler, source, '-dRELEASE', opt, '-Fu' + str(source.parent))
                    run(out, exe, expect=marker)
                    print('PASS', name, opt, flush=True)
                except SystemExit as exc:
                    print('FAIL', name, opt, exc, flush=True)
                    failed.append((name, opt))
    if failed:
        raise SystemExit(str(failed))
    print('OPTIMIZER_SEMANTICS_OK', 2 * len(CASES))


if __name__ == '__main__':
    main(Path(sys.argv[1]).absolute())
