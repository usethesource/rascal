module lang::rascal::tests::functionality::KeywordParameterExtend3::Extending

extend lang::rascal::tests::functionality::KeywordParameterExtend3::Extended;

// A function without keyword parameters extends functions that have them

str show(d(1)) = "one";
str show(D x) = "two" when d(2) := x;

str (D) showValue = show;

test bool extendingFunction() = show(d(1)) == "one" && show(d(2)) == "two";
test bool extendedFunction() = show(d(3)) == "default0" && show(e()) == "default0";
test bool extendedFunctionWithKeywordParameter() = show(e(), k = 3) == "default3";
test bool extendedCallsExtending() = show(wrap(d(1))) == "wrap(one)" && show(wrap(d(2))) == "wrap(two)";
test bool extendedCallsExtended() = show(wrap(e())) == "wrap(default1)";
test bool overloadedFunctionValue() = showValue(d(1)) == "one" && showValue(e()) == "default0" && showValue(wrap(d(2))) == "wrap(two)";
