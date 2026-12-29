module lang::rascal::tests::functionality::KeywordParameterImport3::Importing

import lang::rascal::tests::functionality::KeywordParameterImport3::Imported;

// The value of an imported, overloaded, function with keyword parameters

str (int) showInt = show;

test bool importedOverloadedFunctionValue() = showInt(3) == "int 4";
test bool importedOverloadedFunction() = show(3, k = 2) == "int 5" && show("a") == "str a1";
