module lang::rascal::tests::concrete::Visit

import ParseTree;
import util::ParseErrorRecovery;

lexical Id = [a-z]+ !>> [a-z];
layout Whitespace = [\ ]* !>> [\ ];

syntax Exp = var: Id name | add: Exp lhs "+" Exp rhs | par: "(" Exp exp ")";
syntax Stat = assign: Id name ":=" Exp exp | block: "{" Stat* stats "}";
syntax Pair = Stat first ";" Stat second ".";

// Ambiguous trees

private Exp ambExp() = parse(#Exp, "a + b + c", allowAmbiguity=true);

test bool visitAmbId() { int n = 0; visit(ambExp()) { case (Id) `a`: n += 1; } return n == 2; }
test bool visitAmbAdd() { int n = 0; visit(ambExp()) { case (Exp) `<Exp _> + <Exp _>`: n += 1; } return n == 4; }
test bool visitAmbExp() { int n = 0; visit(ambExp()) { case (Exp) _: n += 1; } return n == 11; }
test bool topDownVisitAmbId() { int n = 0; top-down visit(ambExp()) { case (Id) `a`: n += 1; } return n == 2; }
test bool replaceInAmb() {
    Exp e = visit(ambExp()) { case (Id) `a` => (Id) `z` };
    if(/(Id) `a` := e) return false;
    return /(Id) `z` := e;
}
test bool deepMatchAmbAdd() = (0 | it + 1 | /(Exp) `<Exp _> + <Exp _>` := ambExp()) == 4;
test bool deepMatchAmbExp() = (0 | it + 1 | /(Exp) _ := ambExp()) == 11;

// Visiting strategies

private Stat blockStat() = [Stat] "{ a := (b) c := d }";

test bool bottomUpBreakVisit() { int n = 0; bottom-up-break visit(blockStat()) { case (Id) `a`: n += 1; case (Id) `d`: n += 1; } return n == 2; }
test bool bottomUpBreakReplace() = "<bottom-up-break visit(blockStat()) { case (Id) `a` => (Id) `z` }>" == "{ z := (b) c := d }";
test bool topDownReplace() = "<top-down visit(blockStat()) { case (Id) `a` => (Id) `z` }>" == "{ z := (b) c := d }";
test bool topDownBreakReplace() = "<top-down-break visit(blockStat()) { case (Id) `a` => (Id) `z` }>" == "{ z := (b) c := d }";
test bool innermostReplace() = "<innermost visit(blockStat()) { case (Exp) `(<Exp e>)` => e }>" == "{ a := b c := d }";
test bool outermostReplace() = "<outermost visit(blockStat()) { case (Exp) `(<Exp e>)` => e }>" == "{ a := b c := d }";

// The children of an error tree are visited as well

private Pair errorPair() = parse(#Pair, "a := b ; c ! d.", allowRecovery=true, allowAmbiguity=true);

test bool errorPairHasError() = hasParseErrors(errorPair());
test bool visitErrorTree() { set[str] ids = {}; visit(errorPair()) { case (Id) x: ids += "<x>"; } return ids == {"a", "b", "c"}; }
test bool deepMatchErrorTree() = {"<x>" | /(Id) x := errorPair()} == {"a", "b", "c"};
test bool replaceInErrorTree() {
    Pair p = visit(errorPair()) { case (Id) `c` => (Id) `z` };
    return {"<x>" | /(Id) x := p} == {"a", "b", "z"};
}
