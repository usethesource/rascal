module lang::rascal::tests::concrete::ModulesWithStoredParsers

import util::Reflective;
import IO;
import ParseTree;
import util::Math;
import lang::rascal::grammar::storage::ModuleParserStorage;

lexical W = [\ ];
layout L = W*;
lexical A = [A];
syntax As = A+;

test bool storeParserNonModule() {
  storeParsers(#As, |memory://test-tmp/parsersA.jar|);
  p = loadParsers(|memory://test-tmp/parsersA.jar|);

  return p(type(sort("As"), ()), "A A", |origin:///|) == parse(#As, "A A", |origin:///|);
}

test bool loadParserForNonterminal() {
  storeParsers(#As, |memory://test-tmp/parserAs.jar|);
  p = loadParser(#As, |memory://test-tmp/parserAs.jar|);

  return p("A A", |origin:///|) == parse(#As, "A A", |origin:///|);
}

// Like stored parsers, generated parsers do not use the definitions in their nonterminal argument

test bool parsersUseGivenGrammar() {
  p = parsers(#As);

  return p(type(sort("As"), ()), "A A", |origin:///|) == parse(#As, "A A", |origin:///|);
}

loc constructExampleProject() {
    root = |memory://test-tmp/example-prj-<"<arbInt()>">|;
    newRascalProject(root);
    return root;
}

// fix for target scheme not working for "non-existing" projects
PathConfig getTestPathConfig(loc root) {
    pcfg = getProjectPathConfig(root);
    pcfg.bin = root + "target/classes";
    // remove std to avoid generating parsers for all modules in the library that contain syntax definitions
    pcfg.srcs -= [|project://rascal/src/org/rascalmpl/library/|];
    return pcfg;
}

test bool storeModuleParsersWorkedSimpleGrammar() {
    root = constructExampleProject();
    writeFile(root + "src/main/rascal/A.rsc", "module A
        'lexical A = [A];
        ");
    
    storeParsersForModules(getTestPathConfig(root));
    
    return exists(root + "target/classes/A.parsers");
}

test bool storeModuleParsersWorkedForBiggerGrammar() {
    root = constructExampleProject();
    writeFile(root + "src/main/rascal/A.rsc", "module A
        'lexical W = [\\ ];
        'layout L = W*;
        'lexical A = [A];
        'syntax As = A+;
        ");
    
    storeParsersForModules(getTestPathConfig(root));
    
    return exists(root + "target/classes/A.parsers");
}

