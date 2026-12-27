@license{
  Copyright (c) 2009-2015 CWI
  All rights reserved. This program and the accompanying materials
  are made available under the terms of the EclipseLicense v1.0
  which accompanies this distribution, and is available at
  http://www.eclipse.org/legal/epl-v10.html
}
@contributor{Jurgen J. Vinju - Jurgen.Vinju@cwi.nl - CWI}
@contributor{Paul Klint - Paul.Klint@cwi.nl - CWI}
@contributor{Bert Lisser - Bert.Lisser@cwi.nl - CWI}
module lang::rascal::tests::functionality::Statement
  
import List;
import Exception;

// testAssert
  
test bool testAssert1() {return assert 3 > 2;}
test bool testAssert2() {return assert 3 > 2: "Yes assert succeeds";}
  	   
@expected{AssertionFailed}
test bool assertError1() {assert 1 == 2;return false;}

@expected{AssertionFailed}
test bool assertError2() {assert 1 == 2: "1 really differs from 2"; return false;}
  
// assignment
  
test bool assignment1() {int x = 3; return x == 3;}
test bool assignment2() {int x = 3; x = 4; return  x == 4;}
test bool assignment3() {return {<x, y> = <3, 4>; (x == 3) && (y == 4);};}
test bool assignment4() {return {<x, y, z> = <3, 4, 5>; (x == 3) && (y == 4) && (z == 5);};}
test bool assignment5() {return {<x, y> = <3, 4>; x = 5; return (x == 5) && (y == 4);};}
  
test bool assignment6() {int x = 3; x += 2; return x == 5;}
test bool assignment7() {int x = 3; x -= 2; return x == 1;}
test bool assignment8() {int x = 3; x *= 2; return x == 6;}
test bool assignment9() {int x = 3; x /= 2; return x == 1;}
  		
test bool assignment10() {list[int] x = [0,1,2]; return x == [0,1,2];}
test bool assignment11() {list[int] x = [0,1,2]; return x[0] == 0;}
test bool assignment12() {list[int] x = [0,1,2]; return x[1] == 1;}
test bool assignment13() {list[int] x = [0,1,2]; return  x[2] == 2;}
test bool assignment14() {return {list[int] x = [0,1,2]; x[1] = 10; (x[0] == 0) && (x[1] == 10) && (x[2] == 2);};}
  
test bool assignment15() {return {map[int,int] x = (0:0,1:10,2:20); x == (0:0,1:10,2:20);};}
test bool assignment16() {return {map[int,int] x = (0:0,1:10,2:20); x[1] = 15; (x[0] == 0) && (x[1] == 15) && (x[2] == 20);};}
  
test bool assignment17() {set[int] x = {0,1,2}; return x == {0,1,2};}
test bool assignment18() {set[int] x = {0,1,2}; x = x + {3,4}; return x == {0,1,2, 3,4};}
  
test bool assignment19() {rel[str,list[int]] s = {<"a", [1,2]>, <"b", []>, <"c", [4,5,6]>}; return s != {};}
test bool assignment20() {rel[str,list[int]] s = {<"a", [1,2]>, <"b", []>, <"c", [4,5,6]>};return s != {};}
  
// block
  
test bool block1() {int x = 3; x = 4; return x ==4;}
test bool block2() {int x = 3; x = 4; return x == 4;}
  
// testBreak
  
test bool testBreak() {int n = 0; while(n < 10){ n = n + 1; break;}; return n == 1;}
  
  
// testContinue
  
  	    /* no tests available */
  
// doWhile
  
test bool doWhile1() {return {int n = 0; m = 2; do {m = m * m; n = n + 1;} while (n < 1); (n == 1) && (m == 4);};}
test bool doWhile2() {return {int n = 0; m = 2; do {m = m * m; n = n + 1;} while (n < 3); m == 256;};}
  	
// testWhile
  
test bool testWhile1() {return {int n = 0; int m = 2; while(n != 0){ m = m * m;}; (n == 0)&& (m == 2);};}
test bool testWhile2() {return {int n = 0; int m = 2; while(n < 3){ m = m * m; n = n + 1;}; (n ==3) && (m == 256);};}

test bool testWhileWithBacktracking1() {
    list[list[int]] res = [];
    l:while([*int x, *int _] := [1,2,3]) {
        res = res + [ x ];
        fail l;
    }
    return res ==  [[],[1],[1,2],[1,2,3]];
}

test bool testWhileWithBacktracking2() {
    list[list[int]] res = [];
    
    while(true) {
        res = res + [ [999] ];
        fail;
    }
    return res == [[999]];
}

test bool testWhileWithBacktracking3(){
    list[list[int]] res = [];
   
    n = 0;
    while([*int x, *int y] := [3,4,3,4], n < 3) {
        if(x == y) {
            res = res + [ x ];
            n = n + 1;
        } else {
            res = res + [ [0] ];
            fail;
        }
    }
    return res ==  [[0],[0],[3,4],[0],[0],[3,4],[0],[0],[3,4]];
}

test bool testWhileWithBacktracking4(){
    list[list[int]] res = [];

    n = 0;
    while(n < 3) {
        res = res + [ [10] ];
        n = n + 1;
    }
    return res == [[10],[10],[10]];
}

test bool testWhileWithBacktracking5(){
    list[list[int]] res = [];

    n = 0;
    while(1 == 1, n < 3) {
        res = res + [ [11] ];
        n = n + 1;
    }
    return res == [[11],[11],[11]];
}

test bool testWhileWithBacktracking6(){
    list[list[int]] res = [];

    n = 0;
    while(1 == 2 || n < 3) {
        res = res + [ [12] ];
        n = n + 1;
    }
    return res ==  [[12],[12],[12]];
}

test bool labelledWhileContinue(){
  res = "";
  n = 0;
  next_fun:
    while(_n <- [3,3], n < 2){                       
       n += 1;
       try {
           throw "NO";
       } catch "NO": {
           res += "NO";
           continue next_fun;
       }
   }
   return res == "NONO";
}

@ignoreCompiler{FIXME: pre and post should be reset to undefined on loop entry}
test bool testWhileWithPatternVariables(){
    syms = [10,9,1,3,5];
    while([*pre, x, y, *post] := syms, x > y){
      syms = [*pre, y, x, *post];
    }
    return syms == [1,3,5,9,10];
}
 	
data D = d(int i) | d();
  
D d(int i) { if (i % 2 == 0) fail d; else return d();}
  
// fail
  
test bool fail1() = d(2) := d(2);
test bool fail2() = d(3) == d();

test bool fail3() {
    int n = 0; 
    loop:for(int _ <- [1,2,3,4], n <= 3) { 
        if(n == 3) {
            fail loop;
        } 
        n = n + 1; 
    } 
    return n == 3;
}

test bool fail4() {
	int main(){
	    if1:if(x <- [1,2,3,4], x <= 3) {
	        if2:if(y <- [4,3,2,1], y >= 3) {
	            if(x != 3) {
	                fail if1;
	            } else if(y != 3) {
	                fail if2;
	            }
	            return x + y;
	        }
	    }
	    return -1;
    }
    return main() == 6;
}

test bool fail5() {
    str trace = "";
    if(true) {
        if(false) {
           ;
        } else {
           trace += "fail inner!";
           fail;
        }
    } else {
        trace += "else outer!";
    }
    return trace == "fail inner!else outer!";
}
  		
// testFor
  
test bool testFor1() {int n = 0; for(int i <- [1,2,3,4]){ n = n + i;} return n == 10;}
test bool testFor2() {int n = 0; for(int i <- [1,2,3,4], n <= 3){ n = n + i;} return n == 6;}
test bool testFor3() {int n = 0; for(int _ <- [1,2,3,4]){ n = n + 1; if (n == 3) break; } return n == 3;}
test bool testFor4() {int n = 0; for(int _ <- [1,2,3,4], n <= 3){ if (n == 3) continue; n = n + 1; } return n == 3;}
test bool testFor5() {int n = 0; loop:for(int _ <- [1,2,3,4], n <= 3){ if (n == 3) fail loop; n = n + 1; } return n == 3;}

// An unlabelled fail in a for statement continues with the next element of that for statement,
// also when the for statement is nested in another statement

list[int] failInForInIf(bool b) { list[int] r = []; if(b) { for(int i <- [1,2,3]) { r += i; fail; } r += 9; } return r; }

test bool failInForInIf1() = failInForInIf(true) == [1,2,3,9];

int failInForInSwitch(int n) { int r = 0; switch(n) { case int _: { for(int i <- [1,2,3]) { r += i; fail; } r += 10; } } return r; }

test bool failInForInSwitch1() = failInForInSwitch(1) == 16;

int failInIfInFor(int _) { int r = 0; for(int i <- [1,2,3]) { if(i > 1) { r += i; fail; } r += 100; } return r; }

test bool failInIfInFor1() = failInIfInFor(1) == 305;

list[int] failInCaseInIf(bool b, list[int] l) { list[int] r = []; if(b) { switch(l) { case [*int x, *int _]: { r += size(x); fail; } } r += 9; } return r; }

test bool failInCaseInIf1() = failInCaseInIf(true, [1,2]) == [0,1,2,9];

list[int] failInDescendantCase(value v) { list[int] r = []; switch(v) { case /[*int x, *int _]: { r += size(x); fail; } } return r; }

test bool failInDescendantCase1() = failInDescendantCase([1,2]) == [0,1,2];

list[int] failInVisitInIf(bool b) { list[int] r = []; if(b) { visit([1,2]) { case [*int x, *int _]: { r += size(x); fail; } } r += 9; } return r; }

test bool failInVisitInIf1() = failInVisitInIf(true) == [0,1,2,9];

list[int] failInTryInIf(bool b) { list[int] r = []; if(b) { try { for(int i <- [1,2]) { r += i; fail; } throw "x"; } catch "x": { for(int i <- [3,4]) { r += i; fail; } r += 9; } } return r; }

test bool failInTryInIf1() = failInTryInIf(true) == [1,2,3,4,9];

list[int] failOuterFor() { list[int] r = []; L: for(int i <- [1,2]) { for(int j <- [1,2]) { r += 10*i+j; fail L; } r += 9; } return r; }

test bool failOuterFor1() = failOuterFor() == [11,21];

list[int] failOuterIf(list[int] l) { list[int] r = []; L: if([*int x, *int _] := l) { for(int _ <- [1,2]) { r += size(x); fail L; } r += 9; } return r; }

test bool failOuterIf1() = failOuterIf([1,2]) == [0,1,2];

// A closure or nested function does not influence the target of a following fail

list[int] failAfterClosure(list[int] l) { list[int] r = []; L: if([*int x, *int _] := l) { int(int) f = int(int n) { for(int _ <- [1,2]) { fail; } return n; }; r += f(size(x)); fail L; } return r; }

test bool failAfterClosure1() = failAfterClosure([1,2]) == [0,1,2];

list[int] failAfterNestedFunction(list[int] l) { list[int] r = []; if([*int x, *int _] := l) { int f(int n) { return n; } r += f(size(x)); fail; } return r; }

test bool failAfterNestedFunction1() = failAfterNestedFunction([1,2]) == [0,1,2];

// fail in a function tries the next match of its formal parameters

int failFunction([*int x, *int _]) { if(size(x) < 2) fail failFunction; return 100 + size(x); }
default int failFunction(list[int] _) = -1;

test bool failFunction1() = failFunction([1,2]) == 102;
test bool failFunction2() = failFunction([1]) == -1;

int failFunction2Formals([*int x, *int _], int n) { if(size(x) < n) fail failFunction2Formals; return 100 + size(x); }
default int failFunction2Formals(list[int] _, int _) = -1;

test bool failFunction2Formals1() = failFunction2Formals([1,2,3], 2) == 102;
test bool failFunction2Formals2() = failFunction2Formals([1,2,3], 4) == -1;

int failFunctionSet({<int a, int _>, *tuple[int,int] _}) { if(a < 3) fail failFunctionSet; return a; }
default int failFunctionSet(set[tuple[int,int]] _) = -1;

test bool failFunctionSet1() = failFunctionSet({<1,2>,<3,4>}) == 3;
test bool failFunctionSet2() = failFunctionSet({<1,2>,<2,4>}) == -1;

int failFunctionDescendant(/[*int x, *int _]) { if(size(x) < 2) fail failFunctionDescendant; return size(x); }
default int failFunctionDescendant(value _) = -1;

test bool failFunctionDescendant1() = failFunctionDescendant([1,2]) == 2;

int failNestedFunction(list[int] l) { int n = 0; int f([*int _, *int _]) { n += 1; fail; } default int f(list[int] _) = n; return f(l); }

test bool failNestedFunction1() = failNestedFunction([1,2]) == 3;

// a constant pattern has one solution: fail continues after it

int failConstantTuple(value v) { int n = 0; if(<1,2> := v) { n += 1; fail; } else n += 10; return n; }
test bool failConstantTuple1() = failConstantTuple(<1,2>) == 11;
test bool failConstantTuple2() = failConstantTuple(<1,3>) == 10;

int failConstantTupleCase(value v) { int n = 0; switch(v) { case <1,2>: { n += 1; fail; } case <int _, int _>: n += 10; } return n; }
test bool failConstantTupleCase1() = failConstantTupleCase(<1,2>) == 11;

int failConstantTupleFormal(<1,2>) { fail; }
default int failConstantTupleFormal(value _) = 7;
test bool failConstantTupleFormal1() = failConstantTupleFormal(<1,2>) == 7;

// each alternative of || is a solution

int failOr(bool a, bool b) { int n = 0; if(a || b) { n += 1; fail; } else n += 100; return n; }
test bool failOr1() = failOr(true, true) == 102;
test bool failOr2() = failOr(false, true) == 101;
test bool failOr3() = failOr(false, false) == 100;

int failOrList(bool a, bool b, list[int] l) { int n = 0; if(a || b, [*int _, *int _] := l) { n += 1; fail; } else n += 100; return n; }
test bool failOrList1() = failOrList(true, true, [1]) == 104;
test bool failOrList2() = failOrList(false, true, [1]) == 102;

int failListOr(list[int] l, bool b) { int n = 0; if([*int _, *int _] := l || b) { n += 1; fail; } else n += 100; return n; }
test bool failListOr1() = failListOr([1,2], true) == 104;

int failSetElement(set[list[int]] s) { int n = 0; if({[int _, int _], *list[int] _} := s) { n += 1; fail; } return n; }
test bool failSetElement1() = failSetElement({[1,2],[3,4],[5]}) == 2;

int failSetDescendant(set[value] s) { int n = 0; if({/int a, *value _} := s) { n += a; fail; } return n; }
test bool failSetDescendant1() = failSetDescendant({[1,2],3}) == 6;

int failRegExp(str s) { int n = 0; if(/<w:[a-z]>/ := s) { n += 1; fail; } return n; }
test bool failRegExp1() = failRegExp("abc") == 3;

int failRegExpList(list[str] l) { int n = 0; if([*str _, /<w:[a-z]>/, *str z] := l) { n += 1; fail; } return n; }
test bool failRegExpList1() = failRegExpList(["ab","c"]) == 3;

test bool labelledForContinue(){
  res = "";
  next_fun:
    for(_n <- [3,3]){                       
       try {
           throw "NO";
       } catch "NO": {
           res += "NO";
           continue next_fun;
       }
   }
   return res == "NONO";
}

// testAppend

/*TODO:?*/
//test bool testAppend() for(int i <- [1,2,3,4]){ 3 * i; } == 12;));
test bool testAppend1() { L = for(int i <- [1,2,3,4]){ append 3 * i; }; return L == [3,6,9,12];}
test bool testAppend2() { L = for(int i <- [1,2,3,4]){ append 3 * i; append 4 *i;}; return L == [3,4,6,8,9,12,12,16];}

test bool testAppend3() {
    res1 = for(2 > 1) append 0;
    res1 = res1 + [ 1 | 2 > 1 ];
    res2 = for(2 < 1) append 2;
    res2 = res2 + [ 3 | 2 < 1 ];
    return res1 + res2 == [0, 1];
}

// We no longer allow dynamically scoped appends
//test bool testAppend4() {
//    res = for(x <- [1,2,3,4]) { int f() { append x; return 4; }; append f(); };
//    return res == [1,4,2,4,3,4,4,4];
//}

// ifThen
  
test bool ifThen1() {int n = 10; if(n < 10){n = n - 4;} return n == 10;}
test bool ifThen2() {int n = 10; if(n < 15){n = n - 4;} return n == 6;}
test bool ifThen3() {int n = 10; l:if(int i <- [1,2,3]){ if (i % 2 != 0) { n = n + 4; fail l; } n = n - 4;} return n == 10;}

// ifThenElse
  
test bool ifThenElse1() {int n = 10; if(n < 10){n = n - 4;} else { n = n + 4;} return n == 14;}
test bool ifThenElse2() {int n = 12; if(n < 10){n = n - 4;} else { n = n + 4;} return n == 16;}

//  solve

rel[int,int] R1 =  {<1,2>, <2,3>, <3,4>};
  
test bool solve1() {
  		  rel[int,int] T =    R1;
  		  solve (T)  T = T + (T o R1);
  		  return T == {<1,2>, <1,3>,<1,4>,<2,3>,<2,4>,<3,4>};
}	
  
test bool solve2() {
  		  int j = 0;
  		  solve (j) if (j < 1000) j += 1;
  		  return j == 1000;
}	
        
@expected{IndexOutOfBounds}
test bool solveIndexOutOfBounds1() {
  			  rel[int,int] T =    R1;
  		  solve (T; -1)  T = T + (T o R1);
    		return T == {<1,2>, <1,3>,<1,4>,<2,3>,<2,4>,<3,4>};
		}

data PAIR = pair(int x, int y);		

set[PAIR] removeIdPairs(set[PAIR] inp){
   res = inp;
   solve(res) {
         if ( { pair(a, b), pair(b, b), *c } := res ) 
              res = { *c, pair(a, b) };
   }
   return res;
}
 
test bool removeIdPairs1() = removeIdPairs({}) == {};
test bool removeIdPairs2() = removeIdPairs({pair(1,2),pair(2,3)}) == {pair(1,2),pair(2,3)};
test bool removeIdPairs3() = removeIdPairs({pair(1,2),pair(2,3),pair(2,2)}) == {pair(1,2),pair(2,3)};
test bool removeIdPairs4() = removeIdPairs({pair(1,2),pair(2,2),pair(2,3),pair(3,3)}) == {pair(1,2),pair(2,3)};
test bool removeIdPairs5() = removeIdPairs({pair(2,2),pair(1,2),pair(2,2),pair(2,3),pair(3,3)}) == {pair(1,2),pair(2,3)};
test bool removeIdPairs6() = removeIdPairs({pair(2,2),pair(3,3),pair(1,2),pair(2,2),pair(2,3),pair(3,3)}) == {pair(1,2),pair(2,3)};


// ---- continue in a while statement evaluates the conditions again, also when the body contains fail

list[int] continueAndFailInIf() { int i = 0; list[int] r = []; while(i < 9) { i += 1; if(i == 2) continue; if(i == 7) break; if(i == 5) fail; r += i; } return r; }
test bool continueInWhile1() = continueAndFailInIf() == [1,3,4,5,6];

list[int] continueInNestedWhile() { int i = 0; list[int] r = []; X: while(i < 3) { i += 1; Y: while(i < 9) { i += 1; if(i == 2) continue Y; if(i == 5) continue X; if(i == 6) fail Y; r += i; } r += 100; } return r; }
test bool continueInWhile2() = continueInNestedWhile() == [3,4];

list[int] continueAndAppend() { int i = 0; return while(i < 5) { i += 1; if(i == 2) continue; if(i == 4) fail; append i; }; }
test bool continueInWhile3() = continueAndAppend() == [1,3,4,5];

@ignoreInterpreter{continue without a label in a loop with a label gives a NullPointerException}
test bool continueInWhile4() { int i = 0; list[int] r = []; X: while(i < 5) { i += 1; if(i == 2) continue; if(i == 4) fail X; r += i; } return r == [1,3]; }

// Conditions with several solutions: `continue` starts again with the first solution, `fail` gives the next one

list[int] continueWithMatch() { int i = 0; list[int] r = []; while([*int x, *int _] := [1,2], i < 4) { i += 1; if(i == 2) continue; r += size(x) + i * 10; } return r; }
test bool continueInWhile5() = continueWithMatch() == [10,30,40];

list[int] continueAndFailWithMatch() { int i = 0; list[int] r = []; X: while([*int x, *int _] := [1,2], i < 6) { i += 1; if(i == 2) continue X; r += i * 10 + size(x); if(i == 3 || i == 4) fail X; r += 100; } return r; }
test bool continueInWhile6() = continueAndFailWithMatch() == [10,100,30,41,52,100,60,100];

test bool continueInFor() = [ *r | r := continueAndFailInFor()] == [10,100,11,12,100];
list[int] continueAndFailInFor() { list[int] r = []; for(int i <- [1], [*int x, *int _] := [1,2]) { int n = (0 | it + 1 | _ <- x); r += i * 10 + n; if(n == 1) continue; if(n == 0) fail; r += 100; } return r; }
