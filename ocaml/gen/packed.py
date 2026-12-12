"""Encode signed integers for Packed_integers.reader."""


def encode(values, radix=32):
    out = []
    terminals = 90 - radix
    for value in values:
        assert isinstance(value, int) and abs(value) < 2**52
        n = 2 * value if value >= 0 else -2 * value - 1
        while n >= terminals:
            n, d = divmod(n - terminals, radix)
            out.append(chr(35 + d))
        code = 35 + radix + n
        out.append(chr(code + (code >= 92)))
    return "".join(out)
