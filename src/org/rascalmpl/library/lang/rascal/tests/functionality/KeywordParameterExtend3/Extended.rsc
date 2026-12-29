module lang::rascal::tests::functionality::KeywordParameterExtend3::Extended

data D = d(int n) | e() | wrap(D x);

default str show(D x, int k = 0) = "default<k>";
default str show(wrap(D x), int k = 0) = "wrap(<show(x, k = k + 1)>)";
