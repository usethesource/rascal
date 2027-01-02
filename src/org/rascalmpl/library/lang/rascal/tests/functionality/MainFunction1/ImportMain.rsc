module lang::rascal::tests::functionality::MainFunction1::ImportMain

import lang::rascal::tests::functionality::MainFunction1::Main;

int() getImportedMain() = main;

test bool callImportedMain() = main() == 42;
test bool importedMainAsValue() = getImportedMain()() == 42;
