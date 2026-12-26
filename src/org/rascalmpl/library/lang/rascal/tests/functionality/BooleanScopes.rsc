module lang::rascal::tests::functionality::BooleanScopes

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
