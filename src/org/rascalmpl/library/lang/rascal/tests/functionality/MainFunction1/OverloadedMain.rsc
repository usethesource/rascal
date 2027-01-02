module lang::rascal::tests::functionality::MainFunction1::OverloadedMain

int main(0) = 0;
default int main(int n) = n + main(n - 1);

int main(str s) = main(3) + 1 when s == "three";

int apply(int(int) f, int n) = f(n);

test bool callOverloadedMain() = main(3) == 6 && main("three") == 7;
test bool overloadedMainAsArgument() = apply(main, 4) == 10;
