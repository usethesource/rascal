module lang::rascal::tests::functionality::KeywordParameterImport3::Imported

str show(int n, int k = 1) = "int <n + k>";
str show(str s, int k = 1) = "str <s><k>";
