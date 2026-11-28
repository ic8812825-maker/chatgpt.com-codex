from fractions import Fraction


def rational(value):
    if type(value) not in (int, str, Fraction):
        raise TypeError("expected exact integer, Fraction or decimal string")
    return Fraction(value)
