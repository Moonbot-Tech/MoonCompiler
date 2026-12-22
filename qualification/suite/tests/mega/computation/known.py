"""Exact arithmetic deviations documented in doc/KNOWN_ISSUES.md."""

from hashlib import sha256

from observations import booleanord, zerowidth, unsignedtails


# Bind each allowance to the reviewed procedures, input vectors and BOTH
# result tables. A new form cannot silently inherit a family's allowance.
REVIEWED = {
    booleanord: "d7d26ce474ede70ef429c46c14b4bc5d7984e8fc08afddaa5df544a0f5729094",
    zerowidth: "e2b23673740f2003bf672071d596dc40ec40c87b5fa54fa48447e6b9b9629e38",
    unsignedtails: "cea2b64113f7dbbae41adb338f651fc6c8679aec61c090760774b44f79b5376f",
}


def known_rows(family, source, expected):
    if family not in REVIEWED:
        return {}
    known = {}
    fingerprint = sha256(source.encode("ascii"))
    for row in expected:
        tag, inputs, want = row
        values = tuple(map(int, want.split()))
        if family is booleanord and len(values) == 4:
            # Only the implicit complement and the implicit AND are byte-wide.
            pick, inverse, masked, explicit = values
            alternate = (pick, inverse & 255, masked & 255, explicit)
        elif family is zerowidth and values[0] == 4:
            # The folded complement widens to Int64. The live control must agree.
            alternate = (8, 4) if len(values) == 2 else (8, -1, *values[2:])
        elif family is unsignedtails:
            # Only the implicit division can use the explicitly signed answer.
            _, unsigned, signed = values
            alternate = (signed, unsigned, signed)
        else:
            continue
        other = " ".join(map(str, alternate))
        if other != want:
            known[row] = other
            fingerprint.update(f"{tag}{inputs} {want} -> {other}\n".encode("ascii"))
    if fingerprint.hexdigest() != REVIEWED[family]:
        raise ValueError(f"{family.__name__}: recheck the known deviations against the strict reference")
    return known
