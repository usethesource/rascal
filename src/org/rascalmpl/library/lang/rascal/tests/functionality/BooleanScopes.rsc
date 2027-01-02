module lang::rascal::tests::functionality::BooleanScopes

import List;

// Combinations of boolean operators, where the operands contain patterns that may have to backtrack.
// A negated match, a negation, any and all have at most one solution: a failure after them
// resumes what precedes them.

syntax AB = "a" | "b";
syntax L = AB* xs;

// ---- !:=, !, any and all

data T = f(T l, T r) | a() | b() | c() | g(int n);
private T tree() = f(a(), f(b(), a()));
private list[T] trees() = [a(), f(a(), b()), f(b(), c()), c()];
test bool noMatch1() { T x = tree(); return /c() !:= x && /b() := x; }
test bool noMatch2() { T x = tree(); return !(/c() !:= x && /c() := x); }
test bool noMatch3() { T x = tree(); return !(/b() !:= x && /b() := x); }
test bool noMatch4() { T x = tree(); return /b() := x && /c() !:= x; }
test bool noMatch5() { T x = tree(); return !(/c() := x) && /b() := x; }
test bool noMatch6() { T x = tree(); return !(/c() := x) && !(/g(_) := x) && /a() := x; }
test bool noMatch7() { T x = tree(); return !(/c() !:= x) || /b() := x; }
test bool noMatch8() { T x = tree(); return /b() !:= x || /b() := x; }
test bool noMatch9() { T x = tree(); return !(/b() !:= x || /c() := x); }
test bool noMatch10() { T x = tree(); if(/c() !:= x, /b() := x) return true; return false; }
test bool noMatch11() { T x = tree(); if(/c() !:= x, /g(_) := x) return false; else return true; }
test bool noMatch12() { int n = 0; for(x <- trees(), /c() !:= x) n += 1; return n == 2; }
test bool noMatch13() { int n = 0; for(x <- trees(), /c() !:= x, /b() := x) n += 1; return n == 1; }
test bool noMatch14() = [x | x <- trees(), !(/c() := x)] == [a(), f(a(), b())];
test bool noMatch15() = [x | x <- trees(), /c() !:= x, /b() := x] == [f(a(), b())];
test bool noMatch16() { T x = tree(); return [*_, 3, *_] !:= [1,2] && [*_, int y, *_] := [1,2] && y == 2; }
test bool noMatch17() { return [*_, int z, *_] := [1,2,3] && [*_, 3, *_] !:= [1,z] && z > 1; }
test bool noMatch18() { return !([*_, int z, *_] := [1,2,3] && [*_, 5, *_] !:= [1,z] && z > 4); }
test bool noMatch19() { return [*_, int z, *_] := [1,2,3] && !([*_, 1, *_] := [z]) && [*_, 3, *_] := [z, 0]; }
test bool noMatch20() { T x = tree(); return /c() !:= x ? /b() := x : false; }
test bool noMatch21() { return !([*_, int z, *_] := [1,2,3] && z > 3) && [*_, int w, *_] := [1,2,3] && w > 2; }
test bool noMatch22() { T x = tree(); return !(/c() := x && true) && /b() := x; }
test bool noMatch23() { T x = tree(); while(/c() !:= x, /b() := x) return true; return false; }
bool noMatchHelper(T x) { switch(x) { case f(p, q): if(/c() !:= q && /b() := q) return true; else fail; default: return false; } }
test bool noMatch24() = noMatchHelper(tree()) && !noMatchHelper(f(a(),c()));
test bool noMatch26() { T x = tree(); return any(int y <- [1,2], y > 1, /c() !:= x) && /b() := x; }
test bool quantor1() { return any(int y <- [1,2,3], y > 2) && [*_, int z, *_] := [1,2] && z > 1; }
test bool quantor2() { return all(int y <- [1,2,3], y > 0) && [*_, int z, *_] := [1,2] && z > 1; }
test bool quantor3() { return !(any(int y <- [1,2,3], y > 2) && [*_, int z, *_] := [1,2] && z > 2); }
test bool quantor4() { return [*_, int z, *_] := [1,2,3] && any(int y <- [1,2], y == z) && z == 2; }
test bool quantor5() { return [*_, int z, *_] := [1,2,3] && any(int y <- [3,4], y == z); }

// ---- ||

list[int] li() = [1,2,3];
bool gt(int a, int b) = a > b;
test bool orMatch1() = ((L) `<AB* _>a<AB* _>` := [L] "bab" && false) || true;
test bool orMatch2() = !((((L) `<AB* _>a<AB* _>` := [L] "bab") && false) || false);
test bool orMatch3() = ([*_, 3, *_] := li() && li() == [1,2,3]) || false;
test bool orMatch4() = ([*_, int x, *_] := li() && x > 5) || ([*_, int x, *_] := li() && x > 2);
test bool orMatch5() = !(([*_, int x, *_] := li() && x > 5) || ([*_, int x, *_] := li() && x > 4));
test bool orMatch6() = [*_, 2, *_] := li() || false;
test bool orMatch7() = [*_, 7, *_] := li() || true;
test bool orMatch8() = ([*_, 3, *_] := li() || false) && ([*_, 9, *_] := li() || true);
test bool orMatch9() { if(([*_, int x, *_] := li() && x > 5) || ([*_, int x, *_] := li() && x > 2)) return x == 3; return false; }
test bool orMatch10() { bool r = ([*_, 3, *_] := li() && gt(2,1)) || false; return r; }
test bool orMatch11() { bool r = ([*_, int x, *_] := li() && x > 5) || ([*_, int x, *_] := li() && x > 5); return !r; }
test bool orMatch12() { bool r = ([*_, 2, *_] := li() && false) || true; return r; }
test bool orMatch13() { bool r = ([*_, 2, *_] := li() && false) || ([*_, 3, *_] := li() && gt(1,2)) || [1, *_] := li(); return r; }
test bool orMatch14() = (([*_, int x, *_] := li() && x > 1) || ([*_, int x, *_] := li() && x > 0)) && x == 1;
test bool orValue1() { return !([*_, 7, *_] := li() || false); }
test bool orValue2() { return ([*_, 7, *_] := li() || true) ? true : false; }
test bool orValue3() { int n = 0; if([*_, 7, *_] := li() || true) n = 1; return n == 1; }
test bool orValue4() { int n = 0; if([*_, 7, *_] := li() || false) n = 1; else n = 2; return n == 2; }
test bool orValue5() { bool r = !(([*_, 2, *_] := li() && false) || true); return !r; }
test bool orValue6() { bool r = [*_, 7, *_] := li() || [*_, 3, *_] := li(); return r; }
test bool orValue7() { int n = 0; while([*_, 7, *_] := li() || n < 3) n += 1; return n == 3; }
test bool orValue8() = [x | x <- li(), ([*_, 7, *_] := li() && true) || x > 1] == [2,3];
bool whenHelper(list[int] l) = true when ([*_, 7, *_] := l && true) || size1(l) == 3; default bool whenHelper(list[int] _) = false;
int size1(list[int] l) = (0 | it + 1 | _ <- l);
test bool orValue9() = whenHelper([1,2,3]) && whenHelper([7]) && !whenHelper([1]);
test bool orValue10() = eq(([*_, 7, *_] := li() && true) || true, true);
bool eq(bool a, bool b) = a == b;
test bool orValue11() { bool r = (([*_, 2, *_] := li() && false) || true) && (([*_, 2, *_] := li() && false) || [*_, 3, *_] := li()); return r; }

// The conditions of a `when` are evaluated before the body: a pattern in the body that uses
// a variable from the conditions compares with its value and does not introduce a new variable.

bool whenEqual(int a, int b) = x := a when x := b;
bool whenEqualTyped(int a, int b) = x := a when int x := b;
list[int] whenSelect(list[int] xs, int b) = [x | x <- xs] when x := b;
list[int] whenAdd(list[int] xs, int b) = [x + y | int x <- xs] when y := b;
bool whenPrefix(list[int] a, list[int] b) = [*x, _] := a when [*x] := b;
int whenRepeated(int a) = x when x := a, x := a;
int whenGuard(int a) = x + 1 when x := a, x > 2;
default int whenGuard(int _) = 0;

test bool whenVariableInBodyPattern1() = whenEqual(1, 1);
test bool whenVariableInBodyPattern2() = !whenEqual(1, 2);
test bool whenTypedVariableInBodyPattern() = whenEqualTyped(1, 1) && !whenEqualTyped(1, 2);
test bool whenVariableInComprehensionPattern() = whenSelect([1,2,3,2], 2) == [2,2];
test bool whenVariableInComprehensionResult() = whenAdd([1,2], 10) == [11,12];
test bool whenListVariableInBodyPattern() = whenPrefix([1,2,3], [1,2]) && !whenPrefix([1,2,3], [1,3]);
test bool whenVariableRepeatedInConditions() = whenRepeated(4) == 4;
test bool whenVariableInLaterCondition() = whenGuard(3) == 4 && whenGuard(2) == 0;

// ---- when conditions and formals that have to resume a preceding formal

int whenResumesFormal([*int x, *int y]) = size(x) when size(x) > size(y);
default int whenResumesFormal(list[int] _) = -1;

test bool whenResumesFormal1() = whenResumesFormal([1,2]) == 2 && whenResumesFormal([]) == -1;

int whenResumesSetFormal({int a, *int _}) = a when a > 2;
default int whenResumesSetFormal(set[int] _) = -1;

test bool whenResumesSetFormal1() = whenResumesSetFormal({1,2,3}) == 3 && whenResumesSetFormal({1,2}) == -1;

int formalResumesFormal([*int _, int x, *int _], x) = x;
default int formalResumesFormal(list[int] _, int _) = -1;

test bool formalResumesFormal1() = formalResumesFormal([1,2,3], 2) == 2 && formalResumesFormal([1], 5) == -1;

// ---- || with patterns that fail

bool orTuples(value v) = (<int _, 3> := v) || (<int _, 4> := v);
test bool orTuples1() = orTuples(<1,3>) && orTuples(<1,4>) && !orTuples(<1,5>) && !orTuples(3);
test bool orTuples2() = [1 | (<int _, 3> := v) || (<int _, 4> := v)] == [1] when value v := <1,4>;

bool orSets(set[int] v) = ({int _, 3} := v) || ({int _, 4} := v);
test bool orSets1() = orSets({1,3}) && orSets({1,4}) && !orSets({1,5});

// ---- negated conjunction and disjunction

bool notAnd(list[int] l) = !([*int x, *int y] := l && size(x) == size(y));
test bool notAnd1() = !notAnd([1,2]) && notAnd([1]);

bool notOr(list[int] l) = !([*int _, 2] := l || [*int _, 3] := l);
test bool notOr1() = !notOr([1,2]) && !notOr([3]) && notOr([1]);

// ---- conditional expression as condition

int conditionalAsCondition(bool b) { if(b ? false : true) return 1; else return 0; }
test bool conditionalAsCondition1() = conditionalAsCondition(true) == 0 && conditionalAsCondition(false) == 1;

int matchInConditional(list[int] l) { if((l == [] ? true : [*int _, 2] := l)) return 1; else return 10; }
test bool matchInConditional1() = matchInConditional([]) == 1 && matchInConditional([1,2]) == 1 && matchInConditional([1,3]) == 10;

// ---- regular expressions

test bool regExpResumes1() = /<w:[a-z]>/ := "abc" && w == "b";
test bool regExpResumes2() = !(/<w:[a-z]>/ := "ac" && w == "b");
test bool regExpResumes3() = any(/<w:[ab]>/ <- ["ab"], w == "b");

// ---- nested list after a list variable

int nestedList(list[list[int]] l) = size(x) when [*list[int] _, [*int x, int _], [int y]] := l, y == 9;
default int nestedList(list[list[int]] _) = -1;
test bool nestedList1() = nestedList([[0],[1],[2,3],[9]]) == 1;

// ---- the same list variable in several patterns

bool sameListVar(list[int] a, list[int] b) = ([*int x, *int _] := a) && ([*x, 7] := b);
test bool sameListVar1() = sameListVar([1,2], [1,7]) && sameListVar([1,2], [7]) && !sameListVar([1,2], [2,7]);

int failSameListVar(list[int] a, list[int] b) { int n = 0; if([*int x, *int _] := a, [*x, *int _] := b) { n += 1; fail; } return n; }
test bool failSameListVar1() = failSameListVar([1,2], [1,2]) == 3;
test bool failSameListVar2() = failSameListVar([1,2], [1,3]) == 2;

test bool sameListVarNested() = [<[*int x, 1], 2>, [*x, 3]] := [<[5,1], 2>, [5,3]] && x == [5];


// ---- generators with a pattern that may have several solutions

@ignoreInterpreter{`all` fails for a generator with a regular expression}
test bool allRegExpGenerator1() = all(/^[a-z]+$/ <- ["ab", "c"]);
@ignoreInterpreter{`all` fails for a generator with a regular expression}
test bool allRegExpGenerator2() = all(/<w:[a-z]>/ <- ["ab", "c"], w != "d") && !all(/<w:[a-z]>/ <- ["ab", "c"], w != "b");

int regExpGeneratorInConditional(list[str] l) = (/[a-z]/ <- l) ? 1 : 2;
test bool regExpGeneratorInConditional1() = regExpGeneratorInConditional(["1", "ab"]) == 1 && regExpGeneratorInConditional(["1"]) == 2;

int listGeneratorInConditional(list[list[int]] l) = ([*int x, *int _] <- l) ? size(x) : -1;
@ignoreInterpreter{Variables of a generator are not visible in a conditional expression}
test bool listGeneratorInConditional1() = listGeneratorInConditional([[1,2], [2,3,0]]) == 0 && listGeneratorInConditional([]) == -1;

// ---- an element that does not match the pattern of a generator makes `all` false

test bool allNoMatch1() = !all(1 <- [1,2]);
@ignoreInterpreter{`all` skips elements that do not match before the first one that does}
test bool allNoMatch1a() = !all(1 <- [2,1]);
test bool allNoMatch2() = all(1 <- [1,1]);
test bool allNoMatch3() = !all(<1, int x> <- [<1,2>,<2,2>], x == 2);
test bool allNoMatch4() = !all(/^[a-z]+$/ <- ["ab", "1"]);
test bool allNoMatch5() = !all(int _ <- [1, "a"]);
test bool allNoMatch6() = !all([*int x, 0] <- [[1,0],[2]], size(x) == 1);
test bool allNoMatch7() = !all([*int x, *int _, 0] <- [[1,0],[2]], size(x) < 5);
@ignoreInterpreter{`all` fails when a pattern has no more solutions}
test bool allNoMatch8() = all([*int x, *int _, 0] <- [[1,0],[2,3,0]], size(x) < 3) && !all([*int x, *int _, 0] <- [[1,0],[2,3,0]], size(x) < 2);
test bool allNoMatch9() = !all(int x <- [1,2], 1 <- [x]);
test bool allNoMatch10() = !all(2 <- [1..4]) && !all(1 <- [1,3..6]);
test bool allNoMatch11() = !!all(1 <- [1,2]) == false && (!all(1 <- [1,2])) == true;
@ignoreInterpreter{`all` fails for a descendant pattern}
test bool allNoMatch12() = !all(/b() <- trees()) && all(/b() <- [b(), f(b(), b())]) && !all(/g(int n) <- [f(g(1), g(2))], n < 2);
test bool allNoMatch13() = !all({1, *int _} <- [{1,2},{2}]);
test bool allNoMatch14() = !all((AB) `a` <- ([L] "aba").xs);
@ignoreInterpreter{`all` fails for a generator with a concrete pattern}
test bool allNoMatch15() = all((AB) `a` <- ([L] "aaa").xs);

// ---- nested conditional expressions with concrete patterns

int concreteInConditional(L x) = (L) `ab` := x ? 1 : (L) `ba` := x ? 2 : (L) `a<AB y>a` := x ? ("<y>" == "a" ? 3 : 4) : 5;
test bool concreteInConditional1() = [concreteInConditional(x) | x <- [[L] "ab", [L] "ba", [L] "aaa", [L] "aba", [L] "bb"]] == [1, 2, 3, 4, 5];

// ---- else-if chains with conditions that can fail at several places: the else part should not be copied to each of them

data E = p(E l, E r) | q(E e, int n) | r(int n);

int elseIfConstructors(E e) {
  if(p(q(r(1), _), q(_, 2)) := e) return 1;
  else if(p(q(_, 3), q(r(2), _)) := e) return 2;
  else if(p(r(1), q(r(2), 3)) := e) return 3;
  else if(q(q(r(4), 1), 5) := e) return 4;
  else if(p(r(int x), r(int y)) := e) { if(x == y) return 5; else return 6; }
  else return 7;
}
test bool elseIfConstructors1() = [elseIfConstructors(x) | x <- [p(q(r(1),0), q(r(0),2)), p(q(r(1),3), q(r(2),0)), p(r(1), q(r(2),3)), q(q(r(4),1),5), p(r(1),r(1)), p(r(1),r(2)), r(1)]] == [1,2,3,4,5,6,7];

int elseIfAnd(int a, int b) {
  int n = 0;
  if(a == 1, b == 1 && a == b) n = 1; else if(a == 1 && b == 2 && a < b) n = 2; else if(a == 2, b == 1) n = 3; else n = 4;
  return n * 10;
}
test bool elseIfAnd1() = [elseIfAnd(a, b) | <a, b> <- [<1,1>,<1,2>,<2,1>,<2,2>]] == [10,20,30,40];

int elseIfConcrete(L x) { if((L) `ab` := x) return 1; else if((L) `ba` := x) return 2; else if((L) `a<AB _>a` := x) return 3; else return 4; }
test bool elseIfConcrete1() = [elseIfConcrete(x) | x <- [[L] "ab", [L] "ba", [L] "aba", [L] "bb"]] == [1,2,3,4];

int elseInLoop(list[int] l) { int n = 0; for(x <- l) { if(x > 1, x < 5) { if(x == 3) continue; n += x; } else { if(x == 9) break; n += 100; } } return n; }
test bool elseInLoop1() = elseInLoop([1,2,3,4,9,1]) == 106;

int failInElseIf(int a, int b) { int n = 0; X: if(a == 1, b == 1) { n += 1; if(n > 0) fail X; n += 10; } else { n += 100; } return n; }
test bool failInElseIf1() = failInElseIf(1, 1) == 101 && failInElseIf(1, 2) == 100;

str elseIfTemplate(int a, int b, E e) = "<if(a == 1, b == 1){>A<} else {><if(p(r(1), r(_)) := e){>B<} else {><if(a == 2 && b == 2){>C<} else {>D<}><}><}>";
test bool elseIfTemplate1() = [elseIfTemplate(1,1,r(1)), elseIfTemplate(1,2,p(r(1),r(2))), elseIfTemplate(2,2,r(1)), elseIfTemplate(2,1,r(1))] == ["A","B","C","D"];

// ---- nested conditional expressions with conditions that can fail at several places

int nestedConditional(E e) = p(q(r(1), _), q(_, 2)) := e ? 1 : p(q(_, 3), q(r(2), _)) := e ? 2 : p(r(1), q(r(2), 3)) := e ? 3 : q(r(int n), _) := e ? n : 7;
test bool nestedConditional1() = [nestedConditional(x) | x <- [p(q(r(1),0), q(r(0),2)), p(q(r(1),3), q(r(2),0)), p(r(1), q(r(2),3)), q(r(44),1), r(1)]] == [1,2,3,44,7];

int conditionalInDefault(int a, int b = a > 0 && a < 5 ? a : 9, int d = r(int x) := r(b) ? x + 1 : 0) = b + d;
test bool conditionalInDefault1() = conditionalInDefault(1) == 3 && conditionalInDefault(7) == 19 && conditionalInDefault(7, b = 1) == 3;

test bool conditionalInComprehension1() = [x > 1 && x < 4 ? x : 0 | x <- [1..6]] == [0,2,3,0,0];

value conditionalIsLazy(int a) = a != 0 && 10 / a > 2 ? 10 / a : "none";
test bool conditionalIsLazy1() = conditionalIsLazy(0) == "none" && conditionalIsLazy(2) == 5 && conditionalIsLazy(9) == "none";

// ---- loop conditions that need statements in the generated code

test bool whileCondition1() { int i = 0; int n = 0; while(i > 2 && i < 100 ? false : true) { i += 1; if(i == 2) continue; n += 1; } return i == 3 && n == 2; }
test bool whileCondition2() { int i = 0; l = while(any(x <- [1,2,3], x > i)) { i += 1; append i; } return l == [1,2,3]; }
int whileCondition(int k) { int i = 0; while(any(x <- [1,2,3], x > i)) { i += 1; if(i == k) return 100; } return i; }
test bool whileCondition3() = whileCondition(2) == 100 && whileCondition(7) == 3;

test bool doCondition1() { int i = 0; do { i += 1; if(i >= 3) continue; } while(i > 0 && i < 3 ? true : false); return i == 3; }
test bool doCondition2() { int i = 0; do { i += 1; if(i == 2) continue; if(i > 8) break; } while([*int _, 1] := [i, i / 4 + 1]); return i == 4; }
@ignoreInterpreter{A do statement with `any` as condition stops too early}
test bool doCondition3() { int i = 0; l = do { i += 1; append i; } while(any(x <- [1,2,3], x > i)); return l == [1,2,3]; }

// ---- continue and fail after an || as last condition

list[int] continueAfterOr(list[int] l) { list[int] r = []; for(x <- l, x > 2 || [*_, 1] := [x], x != 2) { if(x == 3) continue; r += x; } return r; }
test bool continueAfterOr1() = continueAfterOr([1,2,3,4]) == [1,4];

list[int] continueAfterOrNested() { list[int] r = []; X: for(x <- [1..5]) { for(y <- [1,2,3], y > 1 || x == 2) { if(y == 2) continue X; if(x == 3) break X; if(y == 3) continue; r += x * 10 + y; } r += x; } return r; }
test bool continueAfterOrNested1() = continueAfterOrNested() == [21];

int failAfterOr(int a) { int n = 0; if(a == 1 || a > 0 || a < 5) { n += 1; fail; } else { n += 100; } return n; }
test bool failAfterOr1() = failAfterOr(1) == 103 && failAfterOr(7) == 101 && failAfterOr(-1) == 101;

// ---- a for statement, comprehension or reducer enumerates all alternatives of an ||

private bool same(bool b) = b;

int forOr() { int n = 0; for(true || false || true, true || true) n += 1; return n; }
test bool forOr1() = forOr() == 4;
list[int] forOrAppend() { return for(x <- [1..6], x > 3 || x < 5, x != 2) append x; }
test bool forOr2() = forOrAppend() == [1,3,4,4,5];

list[int] forOr(list[int] l) { list[int] r = []; for(x <- l, (x > 3 || x < 5) && (x == 4 || x > 0)) { if(x == 1) continue; if(x == 5) break; r += x; } return r; }
test bool forOr3() = forOr([1,2,3,4,5]) == [2,3,4,4,4,4];

int forOrReturn() { int n = 0; for(z <- [1,2], z > 0 || z > 1) { n += z; return n; } return -1; }
test bool forOr4() = forOrReturn() == 1;

test bool templateOr1() = "<for(x <- [1,2], x > 1 || x > 0){>a<x><}>" == "a1a2a2";

test bool listComprehensionOr1() = [x | x <- [1..6], x > 3 || x < 5] == [1,2,3,4,4,5];
test bool listComprehensionOr2() = [x | x <- [1..6], (x > 3 || (x < 5 && (x == 2 || x < 9)))] == [1,2,2,3,4,4,5];
test bool listComprehensionOr3() = [x | x <- [1,2], int _ <- [x, 10] || int _ <- [x, 20]] == [1,1,1,1,2,2,2,2];
test bool listComprehensionOr4() = [x + y | x <- [1,2], x > 0 || x > 1, y <- [10, 20], y > 10] == [21,22,22];
test bool listComprehensionOr5() = [x | x <- [1..5], x < 3 || all(i <- [1..3], i > 0)] == [1,1,2,2,3,4];
test bool listComprehensionOr6() = [x | x <- [1..5], x < 3 || (same(x > 0) && !(x == 1))] == [1,2,2,3,4];
test bool listComprehensionOr7() = [x | x <- [1..6], !(x > 3 || x < 2)] == [2,3];
test bool setComprehensionOr1() = {x | x <- [1..6], x > 3 || x == 1} == {1,4,5};
test bool mapComprehensionOr1() = (x : x * x | x <- [1..6], x > 3 || x == 1) == (1:1, 4:16, 5:25);
test bool reducerOr1() = (0 | it + x | x <- [1..6], x > 3 || x < 5) == 19;

// ---- the right-hand side of an assignment reads the variable that is assigned

test bool assignReadsVar1() { res = true; res = res && [*_, 3, *_] := [1,2,3]; return res; }
test bool assignReadsVar2() { res = true; res = [*_, int x, *_] := [1,2,3] && res && x == 2; return res; }
test bool assignReadsVar3() { res = false; res = res || [*_, 3, *_] := [1,2,3]; return res; }
test bool assignReadsVar4() { res = true; res = [*_, int x, *_] := [1,2] && [*_, int y, *_] := [3,4] && x + y == 6 && res; return res; }
test bool assignReadsVar5() { res = true; res = res && /3 := [1,[2,3]]; return res; }
test bool assignReadsVar6() { res = false; res = !res && [*_, 3, *_] := [1,2,3]; return res; }
test bool assignReadsVar7() { res = false; res = !(res && [*_, 3, *_] := [1,2,3]); return res; }
test bool assignReadsVar8() { res = true; res = res && [*_, 4, *_] := [1,2,3]; return !res; }

test bool assignReadsVarInLoop() {
    list[bool] r = [];
    res = true;
    for(i <- [1,2,3]) { res = res && [*_, i, *_] := [1,2,3]; r += res; }
    return r == [true, true, true];
}

bool assignReadsVarInIf(bool c) { bool res = true; if(c) res = res && [*_, 3, *_] := [3]; return res; }
test bool assignReadsVarInIf1() = assignReadsVarInIf(true) && assignReadsVarInIf(false);

private bool assigned = true;
private bool readAssigned() = assigned;
test bool assignReadsVarViaFunction() { assigned = true; assigned = readAssigned() && [*_, 3, *_] := [1,2,3]; return assigned; }

test bool assignReadsVarViaClosure() {
    res = true;
    bool() readB = bool() { return res; };
    res = readB() && [*_, 3, *_] := [1,2,3];
    return res;
}

// ---- ||, where the alternatives bind the same variables

// list variables
bool sameOrL(list[int] l) { if([*int a, 9] := l || [*int a, 3] := l) return a == [1,2]; return false; }
test bool sameOrList1() = sameOrL([1,2,3]) && sameOrL([1,2,9]) && !sameOrL([1,2,4]);
list[int] sameOrM(list[int] l) { if([1, *elm] := l || [2, *elm] := l) return elm; return []; }
test bool sameOrList2() = sameOrM([1,5]) == [5] && sameOrM([2,6,7]) == [6,7] && sameOrM([3,8]) == [];
list[int] sameOrN(list[int] l) { if([1, *int a] := l || [2, *int a] := l || [*int a, 3] := l) return a; return []; }
test bool sameOrList3() = sameOrN([1,5]) == [5] && sameOrN([2,6,7]) == [6,7] && sameOrN([8,3]) == [8] && sameOrN([4]) == [];
list[int] sameOrO(list[int] l) { if([*int a, 9, *int b] := l || [*int b, 3, *int a] := l) return a + [0] + b; return []; }
test bool sameOrList4() = sameOrO([1,9,2]) == [1,0,2] && sameOrO([1,3,2]) == [2,0,1] && sameOrO([4]) == [];
list[int] sameOrBack(list[int] l) { list[int] r = []; for([*int a, 1, *_] := l || [*int a, 2, *_] := l) r += size(a); return r; }
test bool sameOrListFor() = sameOrBack([1,2,1]) == [0,2,1] && sameOrBack([2,2]) == [0,1] && sameOrBack([3]) == [];
list[int] sameOrCond(list[int] l) { if([*int a, 1, *_] := l && size(a) > 1 || [*int a, 2, *_] := l && size(a) > 2) return a; return [0]; }
test bool sameOrListCond() = sameOrCond([1,2,1]) == [1,2] && sameOrCond([3,3,3,2]) == [3,3,3] && sameOrCond([1,2]) == [0];
list[int] sameOrAfter(list[int] l) { if([*int a, 1, *_] := l || [*int a, 2, *_] := l, size(a) > 1) return a; return [0]; }
test bool sameOrListAfter() = sameOrAfter([1,2,1]) == [1,2] && sameOrAfter([3,3,2,1]) == [3,3,2] && sameOrAfter([3,3,2]) == [3,3] && sameOrAfter([1,2]) == [0];
list[int] sameOrFail(list[int] l) { list[int] r = []; if([*int a, 1, *_] := l || [*int a, 2, *_] := l) { r += size(a); fail; } return r; }
test bool sameOrListFail() = sameOrFail([1,2,1]) == [0,2,1];
list[int] sameOrTwice(list[int] l) { if([*int a, 9, *a] := l || [*int a, 3, *a] := l) return a; return [0]; }
test bool sameOrListTwice() = sameOrTwice([1,2,9,1,2]) == [1,2] && sameOrTwice([5,3,5]) == [5] && sameOrTwice([5,3,6]) == [0];
list[int] sameOrTwice2(list[int] l) { if([*int a, 9] := l && [*a, _] := l || [*int a, 3] := l && [*a, _] := l) return a; return [0]; }
test bool sameOrListTwice2() = sameOrTwice2([1,9]) == [1] && sameOrTwice2([1,3]) == [1] && sameOrTwice2([1,4]) == [0];
// element variables
int sameOrI(list[int] l) { if([int a, 9] := l || [int a, 3] := l) return a; return 0; }
test bool sameOrInt1() = sameOrI([1,9]) == 1 && sameOrI([2,3]) == 2 && sameOrI([2,4]) == 0;
int sameOrJ(value l) { if(<int a, 9> := l || <int a, 3> := l || g(int a) := l || int a := l) return a; return 0; }
test bool sameOrInt2() = sameOrJ(<1,9>) == 1 && sameOrJ(<2,3>) == 2 && sameOrJ(g(4)) == 4 && sameOrJ(5) == 5 && sameOrJ("x") == 0;
int sameOrK(int k) { if(int a := k && a > 5 || int a := k + 10 && a < 13) return a; return 0; }
test bool sameOrInt3() = sameOrK(6) == 6 && sameOrK(1) == 11 && sameOrK(4) == 0;
int sameOrQ(list[int] l) { if([elm, 9] := l || [elm, 3] := l) return elm; return 0; }
test bool sameOrInt4() = sameOrQ([1,9]) == 1 && sameOrQ([2,3]) == 2 && sameOrQ([2,4]) == 0;
int sameOrBecomes(T x) { if(f(b:g(_), g(1)) := x || f(g(2), b:g(_)) := x) return b.n; return 0; }
test bool sameOrBecomes1() = sameOrBecomes(f(g(7),g(1))) == 7 && sameOrBecomes(f(g(2),g(8))) == 8 && sameOrBecomes(f(g(3),g(8))) == 0;
int sameOrDesc(value x) { if(/g(int a) := x || /int a := x) return a; return 0; }
test bool sameOrDesc1() = sameOrDesc([g(3)]) == 3 && sameOrDesc([4]) == 4 && sameOrDesc("x") == 0;
// sets, strings
set[int] sameOrS(set[int] s) { if({*int a, 9} := s || {*int a, 3} := s) return a; return {}; }
test bool sameOrSet1() = sameOrS({1,9}) == {1} && sameOrS({1,3}) == {1} && sameOrS({1,4}) == {};
set[int] sameOrS2(value s) { if({*int a} := s || <{*int a}, 3> := s) return a; return {}; }
test bool sameOrSet2() = sameOrS2({1,9}) == {1,9} && sameOrS2(<{1,4},3>) == {1,4} && sameOrS2(5) == {};
int sameOrS3(set[int] s) { if({int a, 9} := s || {int a, 3, 4} := s) return a; return 0; }
test bool sameOrSet3() = sameOrS3({1,9}) == 1 && sameOrS3({1,3,4}) == 1 && sameOrS3({1}) == 0;
// other contexts
int sameOrElse(list[int] l) { if([*int a, 9] := l || [*int a, 3] := l) { return size(a); } else { return -1; } }
test bool sameOrElse1() = sameOrElse([1,2,9]) == 2 && sameOrElse([1,3]) == 1 && sameOrElse([4]) == -1;
int sameOrComplete(list[int] l) { int r = 0; if([*int a, 9] := l || [*int a, 3] := l) { r += size(a) + 1; } else { r = 100; } r += 1000; return r; }
test bool sameOrComplete1() = sameOrComplete([1,2,9]) == 1003 && sameOrComplete([1,3]) == 1002 && sameOrComplete([4]) == 1100;
list[int] sameOrTern(list[int] l) = ([*int a, 9] := l || [*int a, 3] := l) ? a : [0];
test bool sameOrTern1() = sameOrTern([1,2,9]) == [1,2] && sameOrTern([1,3]) == [1] && sameOrTern([4]) == [0];
list[int] sameOrTernVar(list[int] l) { list[int] r = ([*int a, 9] := l || [*int a, 3] := l) ? a : [0]; return r + 7; }
test bool sameOrTernVar1() = sameOrTernVar([1,2,9]) == [1,2,7] && sameOrTernVar([1,3]) == [1,7] && sameOrTernVar([4]) == [0,7];
int sameOrTernInt(list[int] l) { return 1 + (([int a, 9] := l || [int a, 3] := l) ? a : 10); }
test bool sameOrTernInt1() = sameOrTernInt([1,9]) == 2 && sameOrTernInt([2,3]) == 3 && sameOrTernInt([4]) == 11;
bool sameOrValue(list[int] l) { bool res = [*int a, 9] := l || [*int a, 3] := l; return res; }
test bool sameOrValue1() = sameOrValue([1,9]) && sameOrValue([1,3]) && !sameOrValue([1]);
bool sameOrValue2(list[int] l) = [int a, 9] := l || [int a, 3] := l;
test bool sameOrValue3() = sameOrValue2([1,9]) && sameOrValue2([1,3]) && !sameOrValue2([1]);
bool sameOrValue4(list[int] l) = ([int a, 9] := l || [int a, 3] := l) && a > 1;
test bool sameOrValue5() = sameOrValue4([2,9]) && sameOrValue4([2,3]) && !sameOrValue4([1,3]) && !sameOrValue4([1]);
bool sameOrNot(list[int] l) = !([*int a, 9] := l || [*int a, 3] := l);
test bool sameOrNot1() = !sameOrNot([1,9]) && !sameOrNot([1,3]) && sameOrNot([1]);
test bool sameOrComp() = [ *a | l <- [[1,9],[2,3],[4]], [*int a, 9] := l || [*int a, 3] := l ] == [1,2];
test bool sameOrComp2() = [ a | l <- [[1,9],[2,3],[4]], [int a, 9] := l || [int a, 3] := l ] == [1,2];
test bool sameOrReducer() = ( 0 | it + a | l <- [[1,9],[2,3],[4]], [int a, 9] := l || [int a, 3] := l ) == 3;
test bool sameOrAny() = any(l <- [[1,9],[2,3],[4]], [int a, 9] := l || [int a, 3] := l, a == 2);
int sameOrWhile() { int n = 0; list[int] l = [1,9,3]; while([*int a, 9] := l || [*int a, 3] := l) { l = a; n += 1; } return n; }
test bool sameOrWhile1() = sameOrWhile() == 2;
int sameOrWhen(list[int] l) = size(a) when [*int a, 9] := l || [*int a, 3] := l;
default int sameOrWhen(list[int] _) = -1;
test bool sameOrWhen1() = sameOrWhen([1,2,9]) == 2 && sameOrWhen([1,3]) == 1 && sameOrWhen([4]) == -1;
int sameOrNested(list[int] l) { if([*int a, 9] := l || (([*int a, 3] := l || [*int a, 4] := l) && size(a) == 1)) return size(a); return -1; }
test bool sameOrNested1() = sameOrNested([1,2,9]) == 2 && sameOrNested([1,3]) == 1 && sameOrNested([1,4]) == 1 && sameOrNested([1,2,4]) == -1;
int sameOrClosure(list[int] l) { if([*int a, 9] := l || [*int a, 3] := l) { int() getSize = int() { return size(a); }; return getSize(); } return -1; }
test bool sameOrClosure1() = sameOrClosure([1,2,9]) == 2 && sameOrClosure([1,3]) == 1 && sameOrClosure([4]) == -1;
int sameOrVisit(list[int] l) { int r = 0; if([*int a, 9] := l || [*int a, 3] := l) { visit([10]) { case int n: r += n + size(a); } } return r; }
test bool sameOrVisit1() = sameOrVisit([1,2,9]) == 12 && sameOrVisit([1,3]) == 11 && sameOrVisit([4]) == 0;
int sameOrAssign(list[int] l) { if([*int a, 9] := l || [*int a, 3] := l) { a += [5,5]; return size(a); } return -1; }
test bool sameOrAssign1() = sameOrAssign([1,2,9]) == 4 && sameOrAssign([1,3]) == 3 && sameOrAssign([4]) == -1;
str sameOrTemplate(list[int] l) = "<if([*int a, 9] := l || [*int a, 3] := l) {><size(a)><} else {>none<}>";
test bool sameOrTemplate1() = sameOrTemplate([1,2,9]) == "2" && sameOrTemplate([1,3]) == "1" && sameOrTemplate([4]) == "none";
int sameOrBound(list[int] l) { list[int] a = [1]; if([*a, 9] := l || [*a, 3] := l) return size(a); return -1; }
test bool sameOrBound1() = sameOrBound([1,9]) == 1 && sameOrBound([1,3]) == 1 && sameOrBound([2,3]) == -1;

// ---- || with many alternatives that can fail at several places (the generated code should not grow exponentially)

data OrMany = of(OrMany x, OrMany y) | og(int n) | oh(str s, OrMany x) | oa() | ow(value v, list[value] l);

bool many(value t) {
    if(   of(og(1), OrMany _) := t || of(og(2), OrMany _) := t || oh("a", OrMany _) := t || oh("b", og(_)) := t || ow(_, [_]) := t
       || <1, 2> := t || <int _, 3> := t || [1, 2] := t || of(OrMany _, og(9)) := t || oh(str _, og(9)) := t || many1(t)) {
        return true;
    }
    return false;
}
bool many1(value t) = <int _, int _, int _> := t || of(oa(), oa()) := t || oh("c", oa()) := t || oh("d", oa()) := t
                    || <1, _, _, 1> := t || <2, _, _, 2> := t || <3, _, _, 3> := t || <4, _, _, 4> := t;
test bool orMany1() = many(of(og(1), oa())) && many(of(og(2), oa())) && many(oh("a", oa())) && many(oh("b", og(3))) && many(ow(1, [1]));
test bool orMany2() = many(<1,2>) && many(<5,3>) && many([1,2]) && many(of(oa(), og(9))) && many(oh("z", og(9)));
test bool orMany3() = many(<1,2,3>) && many(of(oa(), oa())) && many(oh("d", oa())) && many(<4,0,0,4>);
test bool orMany4() = !many(of(og(3), oa())) && !many(oh("b", oa())) && !many(ow(1, [])) && !many(<1,4>) && !many(5) && !many(<4,0,0,3>);

// the alternatives bind the same variable, or variables that are not used
int manyVar(OrMany t) { if(of(og(int n), og(1)) := t || of(og(1), og(int n)) := t || oh("x", og(int n)) := t || oh(str _, of(og(int n), _)) := t) return n; return -1; }
test bool orManyVar1() = manyVar(of(og(7), og(1))) == 7 && manyVar(of(og(1), og(8))) == 8 && manyVar(oh("x", og(3))) == 3 && manyVar(oh("y", of(og(4), oa()))) == 4 && manyVar(of(og(2), og(2))) == -1;

// statements that complete normally
int manyStat(OrMany t) { int r = 0; if(of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) r += 1; r += 10; return r; }
test bool orManyStat1() = manyStat(of(og(1), og(1))) == 11 && manyStat(of(og(2), og(1))) == 11 && manyStat(oh("a", og(1))) == 11 && manyStat(oh("a", oa())) == 10;
int manyElse(OrMany t) { int r = 0; if(of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) { r += 1; } else { r += 2; } r += 10; return r; }
test bool orManyElse1() = manyElse(of(og(1), og(1))) == 11 && manyElse(of(og(2), og(1))) == 11 && manyElse(oh("a", og(1))) == 11 && manyElse(oa()) == 12;
int manyFor(OrMany t) { int r = 0; for(of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) r += 1; return r; }
test bool orManyFor1() = manyFor(of(og(1), og(1))) == 2 && manyFor(of(og(2), og(1))) == 1 && manyFor(oa()) == 0;
int manyFail(OrMany t) { int r = 0; if(of(og(1), _) := t || of(_, og(1)) := t || of(og(_), og(_)) := t) { r += 1; fail; } return r; }
test bool orManyFail1() = manyFail(of(og(1), og(1))) == 3 && manyFail(of(og(2), og(1))) == 2 && manyFail(oa()) == 0;
int manyWhile(list[OrMany] l) { int r = 0; while(r < size(l) && (of(og(1), _) := l[r] || of(_, og(1)) := l[r] || oh("a", og(_)) := l[r])) { r += 1; } return r; }
test bool orManyWhile1() = manyWhile([of(og(1), oa()), of(oa(), og(1)), oh("a", og(1)), oa(), of(og(1), oa())]) == 3;

// values
test bool orManyValue1() { OrMany t = of(og(3), og(1)); bool b = of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t; return b; }
bool manyAnd(OrMany t, int k) = (of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) && k > 2;
test bool orManyAnd1() = manyAnd(of(og(1), oa()), 3) && manyAnd(of(oa(), og(1)), 3) && manyAnd(oh("a", og(1)), 3) && !manyAnd(of(og(1), og(1)), 2) && !manyAnd(oa(), 3);
bool manyAnd2(OrMany t, int k) { bool b = (of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) && k > 2; return b; }
test bool orManyAnd2() = manyAnd2(of(og(1), oa()), 3) && manyAnd2(of(oa(), og(1)), 3) && manyAnd2(oh("a", og(1)), 3) && !manyAnd2(of(og(1), og(1)), 2) && !manyAnd2(oa(), 3);
bool manyAndVar(OrMany t) = (of(og(int n), og(1)) := t || oh("a", og(int n)) := t) && n > 2;
test bool orManyAndVar1() = manyAndVar(of(og(3), og(1))) && manyAndVar(oh("a", og(3))) && !manyAndVar(of(og(1), og(1))) && !manyAndVar(oh("a", og(1))) && !manyAndVar(oa());
bool manyAndSimple(value v) { bool b = (int n := v || <int n, 1> := v || [int n] := v) && n > 2; return b; }
test bool orManyAndSimple1() = manyAndSimple(3) && manyAndSimple(<3,1>) && manyAndSimple([3]) && !manyAndSimple(2) && !manyAndSimple(<3,2>);
bool manyInner(OrMany t, int k) { bool b = k > 0 && (of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t); return b; }
test bool orManyInner1() = manyInner(of(og(1), oa()), 3) && manyInner(oh("a", og(1)), 3) && !manyInner(of(og(1), og(1)), 0) && !manyInner(oa(), 3);
int manyCond(OrMany t) = (of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t) ? 1 : 2;
test bool orManyCond1() = manyCond(of(og(1), oa())) == 1 && manyCond(of(oa(), og(1))) == 1 && manyCond(oh("a", og(1))) == 1 && manyCond(oa()) == 2;
test bool orManyNot1() = !(of(og(1), _) := oa() || of(_, og(1)) := oa() || oh("a", og(_)) := oa());
test bool orManyComp1() = [ x | OrMany x <- [of(og(1), oa()), oa(), of(oa(), og(1)), oh("a", og(1))], of(og(1), _) := x || of(_, og(1)) := x || oh("a", og(_)) := x] == [of(og(1), oa()), of(oa(), og(1)), oh("a", og(1))];
int manyWhen(OrMany t) = 1 when of(og(1), _) := t || of(_, og(1)) := t || oh("a", og(_)) := t;
default int manyWhen(OrMany _) = 2;
test bool orManyWhen1() = manyWhen(of(og(1), oa())) == 1 && manyWhen(of(oa(), og(1))) == 1 && manyWhen(oh("a", og(1))) == 1 && manyWhen(oa()) == 2;
int manyAll(OrMany t) { if(<int _, int _> := <1, 2> || of(og(1), _) := t || of(_, og(1)) := t) return 1; return 2; }
test bool orManyAlwaysMatches1() = manyAll(oa()) == 1;
int manyNested(OrMany t, int k) { if((of(og(1), _) := t && (oh("q", _) := t || of(_, og(2)) := t || of(_, og(3)) := t)) || (of(og(_), og(4)) := t && k > 1) || k == 0 || oh("a", _) := t) return 1; return 2; }
test bool orManyNested1() = manyNested(of(og(1), og(3)), 1) == 1 && manyNested(of(og(1), og(4)), 2) == 1 && manyNested(of(og(1), og(4)), 1) == 2 && manyNested(oa(), 0) == 1 && manyNested(oh("a", oa()), 1) == 1;

// ---- conditional expression and string template with an || that binds a variable

int orTern(value a, value b) = (int n := a || int n := b) ? n : 0;
test bool orTern1() = orTern(3, "a") == 3 && orTern("a", 4) == 4 && orTern(3, 4) == 3 && orTern("a", "b") == 0;
int orTernInExp(value a, value b) { int r = 1 + ((int n := a || int n := b) ? n : 0); return r; }
test bool orTernInExp1() = orTernInExp(3, "a") == 4 && orTernInExp("a", 4) == 5 && orTernInExp("a", "b") == 1;
int orTernReturn(value a, value b) { return (int n := a || int n := b) ? n : 0; }
test bool orTernReturn1() = orTernReturn(3, "a") == 3 && orTernReturn("a", 4) == 4 && orTernReturn("a", "b") == 0;
int orTernThree(value a, value b, value c) = ((int n := a || int n := b) || int n := c) ? n : 0;
test bool orTernThree1() = orTernThree(1, 2, 3) == 1 && orTernThree("a", 2, 3) == 2 && orTernThree("a", "b", 3) == 3 && orTernThree("a", "b", "c") == 0;
int orTernNested(value a, value b) = (int n := a || int n := b) ? ((int m := b || int m := a) ? 10 * n + m : -1) : ((str s := a || str s := b) ? 7 : 0);
test bool orTernNested1() = orTernNested(1, 2) == 12 && orTernNested(1, "a") == 11 && orTernNested("a", 2) == 22 && orTernNested(true, "a") == 7 && orTernNested(true, true) == 0;
bool orTernBool(value a, value b) = (int n := a || int n := b) ? n > 2 : false;
test bool orTernBool1() = orTernBool(3, "a") && orTernBool("a", 4) && !orTernBool(1, 4) && !orTernBool("a", "b");
int orTernWild(value a, value b) = (int _ := a || str _ := b) ? 1 : 0;
test bool orTernWild1() = orTernWild(3, 1) == 1 && orTernWild("a", "b") == 1 && orTernWild("a", 1) == 0;
test bool orTernComp() = [ (int n := x || <int n, _> := x) ? n : 0 | value x <- [1, <2,3>, "a"] ] == [1,2,0];
str orTernTemplate(value a, value b) = "<if(int n := a || int n := b) {>[<n>]<} else {>none<}>";
test bool orTernTemplate1() = orTernTemplate(3, "a") == "[3]" && orTernTemplate("a", 4) == "[4]" && orTernTemplate("a", "b") == "none";
int orTernElse(value a, value b) { int r = 0; if(int n := a || int n := b) { r = n; } else { r = -1; } return r + 10; }
test bool orTernElse1() = orTernElse(3, "a") == 13 && orTernElse("a", 4) == 14 && orTernElse("a", "b") == 9;

// ---- loops that are always left via fail, return, throw or break: the code after such a loop is unreachable

int doExit1(int k) { int n = 0; if(k > 0) { do { n += 1; fail; } while(n < 3); } return n; }
test bool doExitTest1() = doExit1(1) == 1;
int doExit2(int k) { int n = 0; if(k > 0) { do { n += 1; fail; } while(n < 3); } return n; }
test bool doExitTest2() = doExit2(1) == 1;
int doExit3(int k) { int n = 0; if(k > 0) { do { n += 1; fail; } while(n < 3); } else n = 7; return n; }
test bool doExitTest3() = doExit3(1) == 7 && doExit3(0) == 7;
int doExit4(list[int] l) { int n = 0; if([*_, int x, *_] := l) { do { n += x; fail; } while(n < 3); } return n; }
test bool doExitTest4() = doExit4([1,2,3]) == 6;
int doExit5(int k) { int n = 0; if(k > 0) { do { n += 1; if(n > 1) fail; else fail; } while(n < 3); } return n; }
test bool doExitTest5() = doExit5(1) == 1;
int doExit6(int k) { int n = 0; if(k > 0) { do { n += 1; if(n == 2) break; fail; } while(n < 3); } return n; }
test bool doExitTest6() = doExit6(1) == 1;
int doExit7(int k) { int n = 0; X: if(k > 0) { do { n += 1; if(n < 3) { continue; } fail X; } while(n < 5); n += 10; } return n; }
test bool doExitTest7() = doExit7(1) == 3;
int doExit8(int k) { do { return k; } while(k < 3); }
test bool doExitTest8() = doExit8(1) == 1;
int doExit9(int k) { do { if(k > 1) return k; else throw "x"; } while(k < 3); }
test bool doExitTest9() = doExit9(2) == 2;
int doExit10(int k) { int n = 0; if(k > 0) { do { n += 1; fail; } while([*_, int x, *_] := [n] && x < 3); } return n; }
test bool doExitTest10() = doExit10(1) == 1;
int doExit11(int k) { int n = 0; if(k > 0) { do { n += 1; do { n += 1; fail; } while(n < 3); } while(n < 9); } return n; }
test bool doExitTest11() = doExit11(1) == 2;
int doExit12(int k) { int n = 0; if(k > 0) { while(true) { n += 1; fail; } n += 10; } return n; }
test bool doExitTest12() = doExit12(1) == 11;
int doExit13(int k) { int n = 0; L: do { n += 1; do { n += 1; if (n > 3) break L; continue L; } while(n < 3); n += 100; } while(n < 9); return n; }
@ignoreInterpreter{A do statement ignores the label of `break` and `continue` in a nested loop}
test bool doExitTest13() = doExit13(1) == 4;
default int doExit14(int k) = 0;
int doExit14(int k:1) { do { fail; } while(k < 3); }
test bool doExitTest14() = doExit14(1) == 0;
int doExit15(int k) { int n = 0; if(k > 0) { do { n += 1; if(n < 2) break; else fail; } while(n < 3); n += 10; } return n; }
test bool doExitTest15() = doExit15(1) == 11;
int doExit16(int k) { int n = 0; X: if(k > 0) { do { n += 1; if(n > 3) fail X; } while(true); } return n; }
test bool doExitTest16() = doExit16(1) == 4;
int doExit17(int k) { int n = 0; if(k > 0) { while(true) { n += 1; if(n > 3) return n; } } return n; }
test bool doExitTest17() = doExit17(1) == 4;
int doExit18(int k) { int n = 0; do { n += 1; if(n > 3) return n; } while(true); return 0; }
test bool doExitTest18() = doExit18(1) == 4;
int doExit19(int k) { int n = 0; if(k > 0) { do { n += 1; if(n > 3) break; } while(true); n += 10; } return n; }
test bool doExitTest19() = doExit19(1) == 14;
list[int] doExit20(int k) { l = []; if(k > 0) { l = do { append k; fail; } while(k < 3); } return l; }
test bool doExitTest20() = doExit20(1) == [];
int doExit21(int k) { int n = 0; if(k > 0) { do { n += 1; switch(n) { case 1: fail; default: n += 1; } } while(n < 3); n += 10; } return n; }
test bool doExitTest21() = doExit21(1) == 14;
int doExit22(int k) { int n = k; if(k > 0) { do { n += 1; if(n == 2) break; fail; } while(n < 3); n += 10; } return n; }
test bool doExitTest22() = doExit22(1) == 12 && doExit22(2) == 3;
int doExit23(int k) { int n = k; do { n += 1; if(n == 2) continue; return n; } while(n != 2); return 10; }
test bool doExitTest23() = doExit23(1) == 10 && doExit23(2) == 3;
