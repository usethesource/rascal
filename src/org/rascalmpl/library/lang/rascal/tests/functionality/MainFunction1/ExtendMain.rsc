module lang::rascal::tests::functionality::MainFunction1::ExtendMain

extend lang::rascal::tests::functionality::MainFunction1::Main;

int() getExtendedMain() = main;

test bool callExtendedMain() = main() == 42;
test bool extendedMainAsValue() = getExtendedMain()() == 42;
