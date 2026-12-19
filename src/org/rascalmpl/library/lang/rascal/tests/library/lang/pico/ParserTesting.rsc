module lang::rascal::tests::library::lang::pico::ParserTesting

import analysis::grammars::ParserTesting;
import util::Reflective;

test bool runRegressionTests() 
    = reportParserTestModule(|project://rascal/src/org/rascalmpl/library/lang/pico/SyntaxTests.rsc-tests|, pcfg=getProjectPathConfig(|project://rascal|));