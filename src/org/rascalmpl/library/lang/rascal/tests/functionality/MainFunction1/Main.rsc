module lang::rascal::tests::functionality::MainFunction1::Main

// The function main as ordinary function: called directly and used as value

int main() = 42;

int apply(int() f) = f();

int() getMain() = main;

test bool callMain() = main() == 42;
test bool mainAsValue() = getMain()() == 42;
test bool mainAsArgument() = apply(main) == 42;
