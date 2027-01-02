module lang::rascal::tests::functionality::KeywordParameterExtend2::Extending

extend lang::rascal::tests::functionality::KeywordParameterExtend2::Extended;

// Both modules declare a constructor of D with a keyword field x

data D = d2(int x = 2) | d3(int n, int x = n);

bool matchD1(D d) = d1(x = 1) := d;
bool matchD2(D d) = d2(x = 2) := d;
bool matchD3(D d) = d3(_, x = 3) := d;

test bool matchKeywordFieldOfExtended() = matchD1(d1()) && !matchD1(d1(x = 5)) && !matchD1(d2(x = 1));
test bool matchKeywordFieldOfExtending() = matchD2(d2()) && !matchD2(d2(x = 5)) && !matchD2(d1(x = 2));
test bool matchKeywordFieldWithPositional() = matchD3(d3(3)) && matchD3(d3(1, x = 3)) && !matchD3(d3(1));
test bool matchKeywordFieldBinds() = d2(x = int v) := d2(x = 7) && v == 7;
