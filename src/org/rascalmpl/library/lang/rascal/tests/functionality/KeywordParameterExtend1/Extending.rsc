module lang::rascal::tests::functionality::KeywordParameterExtend1::Extending

import lang::rascal::tests::functionality::KeywordParameterExtend1::Extended;

data Vis = publicVis();

data DefInfo(Vis vis = publicVis());

data DefInfo(int y = yGlobal + 1);

// issue 2497
test bool extendedCommonKeyParamNotOverwritten()
    = noDefInfo().x == 42;

// issue 2497
test bool extendingCommonKeyParamNotOverwritten()
    = noDefInfo().vis == publicVis();

test bool importedVariableInCommonKeywordDefault()
    = noDefInfo().y == 44;

test bool importedVariableInCommonKeywordDefaultOverridden()
    = noDefInfo(x = 1, y = 2).x == 1 && noDefInfo(x = 1, y = 2).y == 2;
