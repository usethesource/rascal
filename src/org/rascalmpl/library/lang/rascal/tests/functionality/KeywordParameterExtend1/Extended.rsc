module lang::rascal::tests::functionality::KeywordParameterExtend1::Extended

private int xGlobal = 42;

public int yGlobal = 43;

data DefInfo(int x = xGlobal);

data DefInfo
    = noDefInfo()
    ;

