@license{
   Copyright (c) 2009-2015 CWI
   All rights reserved. This program and the accompanying materials
   are made available under the terms of the Eclipse Public License v1.0
   which accompanies this distribution, and is available at
   http://www.eclipse.org/legal/epl-v10.html
}
@contributor{Jurgen J. Vinju - Jurgen.Vinju@cwi.nl - CWI}
@contributor{Tijs van der Storm - Tijs.van.der.Storm@cwi.nl}
@contributor{Paul Klint - Paul.Klint@cwi.nl - CWI}
@contributor{Arnold Lankamp - Arnold.Lankamp@cwi.nl}
@contributor{Bert Lisser - Bert.Lisser@cwi.nl - CWI}
module lang::rascal::tests::functionality::TryCatch

import Exception;
import List;
import Set;
import Map;
import IO;
import util::Math;
  
data NODEA = fA(int N);
  
data NODEB = fB(int N) | dB(NODEB a, NODEB b);
  
data NODEC = fC(int N) | fin(value V) | dC(NODEC a) | dC(NODEC a, NODEC b);
  
data Exception = divide_by_zero();
  
int classify(value v){
	try { 
		throw v; 
	} catch int _:{ 
		return 1; 
	} 
	catch node _: { 
		return 2; 
 	}
	catch str _: { 
		return 3; 
	} 
	catch: { 
		return 4; 
	}
}
  		
value duplicate(value v){
	try { 
		throw v; 
	} catch int x: {
		return x + x;
	} 
	catch NODEB x: { 
		return dB(x,x); 
	} 
	catch str s: { 
		return s + s; 
	} 
	catch: { 
		return v; 
	} 
}
  			
value dfin(value v){
	value res = 0;
	try { 
		throw v; 
	} catch int x: { 
		res = x + x; 
	} 
	catch NODEC x: { 
		res = dC(x,x); 
	} 
	catch str s: { 
 		res = s + s; 
	} 
	catch: { 
		res = v; 
	} 
	finally { 
		return fin(res); 
	} 
}
  		
int divide(int x, int y) throws divide_by_zero { 
	if(y == 0){ 
		throw divide_by_zero(); 
	} else { 
		return x / y; 
	} 
} 
  	
int safeDivide(int x, int y){ 
	try 
		return divide(x,y); 
	catch:  
 		return 0; 
}


int catchStackThrow(int i) {
	throw i ;
}

value catchStack() {
        int i = 1;
        int y = 0 ;
        while (i < 50) {
            try {
				y = 1 + catchStackThrow(i) ;
            }
            catch int x : {
            	i = x + 1 ;
            }
      }
      return <i> ;
}

// testCatchStack

test bool testCatchStack() = catchStack() == <50> ;


// testClassify
  
test bool testClassify1() = classify(3) == 1;
test bool testClassify2() = classify(fA(3)) == 2;
test bool testClassify3() = classify("abc") == 3;
test bool testClassify4() = classify([1,2,3]) == 4;
  	
// testDuplicate
  	
test bool testDuplicate1() = duplicate(3) == 6;
test bool testDuplicate2() = duplicate(fB(3)) == dB(fB(3),fB(3));
test bool testDuplicate3() = duplicate("abc") == "abcabc";
test bool testDuplicate4() = duplicate(3.5) == 3.5;
  	
// testDFin
  
test bool testDFin1() = dfin(3) == fin(6);
test bool testDFin2() = dfin(fC(3)) == fin(dC(fC(3),fC(3)));
test bool testDFin3() = dfin("abc") == fin("abcabc");
test bool testDFin4() = dfin(3.5) == fin(3.5);
  	
// testDivide

test bool testDivide1() = divide(3, 2) == 1;
test bool testDivide2() = safeDivide(3, 2) == 1;
test bool testDivide3() = safeDivide(3, 0) == 0;
  
// emptyListException
  
test bool emptyListException1() {
	try { 
		head([]); 
  	} catch EmptyList(): 
  		return true; 
  	return false; 
}
  	
// emptyMapException
  
test bool emptyMapException1() { 
	try { 
		getOneFrom(()); 
	} catch EmptyMap(): 
  		return true; 
	return false; 
}
  	
// emptySetException
  
test bool emptySetException1() { 
	try { 
		getOneFrom({}); 
	} catch EmptySet(): 
		return true; 
	return false; 
}
  	
// indexOutOfBoundsException
  
test bool indexOutOfBoundsException1() {
	try { 
		[0,1,2][3]; 
	} catch IndexOutOfBounds(int _): 
		return true; 
	return false; 
}
  
// pathNotFoundException
  
test bool pathNotFoundException1() {
	try {
		S = readFile(|file:///DoesNotExist|);
	} catch PathNotFound(loc _):
		return true;
	return false;
}

test bool emptyTryStatement() {
	try;
	catch: ;
	return return true;
}

test bool emptyTryBlock() {
	try {
	;
	}
	catch: ;
	return return true;
}

// empty catch statement

test bool emptyCatchStatement1() {
	try {
		return true;
	} catch: ;
	return false;
}


int f_using_empty_catch() {
    x = 10;
   try {
         x/0;;
    } catch: ;
    return x;
}

test bool emptyCatchStatement2() {
    return f_using_empty_catch() == 10;
}

// case with wildcard pattern

int f() { throw "abc"; }

test bool afterCatch(){
    try f(); catch _: x=3;
    return true;
}

// empty catch and finally lock

test bool emptyCatchAndFinallyBlock() {
	try {
		return true;
	} catch: ;
	finally { ; }
	return false;
}

int x = 0;

int f_using_finally1() {
    x = 10;
   try {
        return 123456;
    } catch: ;
    finally {
        x = 20;
    }
    return -1;
}

test bool finally1(){   
    return f_using_finally1() == 123456 && x == 20;
}

int f_using_finally2() {
    x = 10;
   try {
        return 123456;
    } catch: ;
    finally {
        x = 20;
        return 789;
    }
}

test bool finally2(){   
    return f_using_finally2() == 789 && x == 20;
}


  
  
  	
 
 

data CATCHFAIL = e1(int n) | e2(list[int] elems) | e3(set[int] members);

// fail in a catch: the handler does not match, so the next handler is tried or the exception is rethrown

int catchFail1() { try { throw 5; } catch _: fail; }
test bool catchFailRethrow1() { try { catchFail1(); } catch 5: return true; return false; }
int catchFail2b() { try { throw 5; } catch int n: { if(n != 5) return n; fail; } }
test bool catchFailRethrow2() { try { catchFail2b(); } catch 5: return true; return false; }
int catchFail3() { try { throw 5; } catch 5: fail; }
test bool catchFailRethrow3() { try { catchFail3(); } catch int n: return n == 5; return false; }
int catchFail4() { try { throw e1(5); } catch e1(int _): fail; }
test bool catchFailRethrow4() { try { catchFail4(); } catch e1(5): return true; return false; }
int catchFail5() { try { throw 5; } catch exc: fail; }
test bool catchFailRethrow5() { try { catchFail5(); } catch 5: return true; return false; }
int catchFail6() { try { throw 5; } catch value v: fail; }
test bool catchFailRethrow6() { try { catchFail6(); } catch 5: return true; return false; }

bool isString(value v) = str _ := v;

int catchFailNext(value v) {
    try { throw v; }
    catch int n: { if(n <= 10) return n; fail; }
    catch 20: return 200;
    catch e1(int n): { if(n <= 10) return n; fail; }
    catch e1(20): return 201;
    catch int n: return -n;
    catch exc: { if(!isString(exc)) return 300; fail; }
    catch _: return 400;
}
test bool catchFailNext1() = catchFailNext(5) == 5;
test bool catchFailNext2() = catchFailNext(20) == 200;
test bool catchFailNext3() = catchFailNext(30) == -30;
test bool catchFailNext4() = catchFailNext(e1(5)) == 5;
test bool catchFailNext5() = catchFailNext(e1(20)) == 201;
test bool catchFailNext6() = catchFailNext(e1(30)) == 300;
test bool catchFailNext7() = catchFailNext("a") == 400;
test bool catchFailNext8() = catchFailNext(true) == 300;

list[int] catchFailOrder(value v) {
    r = [];
    try { r += 0; throw v; }
    catch int n: { r += 1; if(n > 1) { ; } else { r += 2; return r; } fail; }
    catch int n: { r += 3; switch(n) { case 3: ; default: { r += 4; return r; } } fail; }
    catch: r += 5;
    finally r += 6;
    return r + 7;
}
test bool catchFailOrder1() = catchFailOrder(1) == [0,1,2];
test bool catchFailOrder2() = catchFailOrder(2) == [0,1,3,4];
test bool catchFailOrder3() = catchFailOrder(3) == [0,1,3,5,6,7];
test bool catchFailOrder4() = catchFailOrder("a") == [0,5,6,7];

// the next match of the pattern is tried first

list[int] catchFailBacktrack(value v, int m) {
    r = [];
    try { throw v; }
    catch e2([*_, int x, *_]): { r += x; if(x >= m) return r + 100; fail; }
    catch e2(list[int] l): r += [200, *l];
    return r;
}
test bool catchFailBacktrack1() = catchFailBacktrack(e2([1,2,3]), 1) == [1,100];
test bool catchFailBacktrack2() = catchFailBacktrack(e2([1,2,3]), 3) == [1,2,3,100];
test bool catchFailBacktrack3() = catchFailBacktrack(e2([1,2,3]), 4) == [1,2,3,200,1,2,3];
int catchFailBacktrackReturn(value v, int m) {
    try { throw v; } catch e3({int x, *_}): { if(x >= m) return x; fail; }
}
test bool catchFailBacktrackReturn1() = catchFailBacktrackReturn(e3({1,2,3}), 3) == 3;
test bool catchFailBacktrackReturn2() { try { catchFailBacktrackReturn(e3({1,2,3}), 4); } catch e3(_): return true; return false; }

// the enclosing construct is not affected

list[int] catchFailInFor() {
    r = [];
    for(int i <- [1,2,3]) { try { throw i; } catch 2: { r += 10; fail; } catch int n: r += n; r += 0; }
    return r;
}
test bool catchFailInFor1() = catchFailInFor() == [1,0,10,2,0,3,0];
list[int] catchFailInIf() {
    r = [];
    if([*_, int x, *_] := [1,2,3]) { r += x; try { throw x; } catch int n: { if(n == 3) return [3]; fail; } catch 1: r += 11; catch 2: r += 12; r += 0; } else r += 9;
    return r;
}
test bool catchFailInIf1() = catchFailInIf() == [1,11,0];
int catchFailInSwitch(int k) {
    switch(k) { case int n: { try { throw n; } catch 1: fail; catch int m: return 10 + m; } case 1: return 2; }
    return 0;
}
test bool catchFailInSwitch1() = catchFailInSwitch(1) == 11;
int catchFailInVisit(value v) {
    n = 0;
    visit(v) { case int k: { try { throw k; } catch 1: fail; catch int m: n += m; } default: { try { throw 1; } catch _: { n += 100; } } }
    return n;
}
test bool catchFailInVisit1() = catchFailInVisit([1,2]) == 103;
test bool catchFailInVisitDefault() { try { visit([1]) { default: try { throw 7; } catch _: fail; } } catch 7: return true; }

// nested try

list[int] catchFailNested() {
    r = [];
    try { try { throw 5; } catch int _: { r += 1; fail; } finally r += 2; } catch int n: r += n;
    return r;
}
test bool catchFailNested1() = catchFailNested() == [1,2,5];
list[int] catchFailInner() {
    r = [];
    try { throw 1; } catch int _: { try { throw 2; } catch 2: { r += 2; fail; } catch int _: r += 3; r += 4; }
    return r;
}
test bool catchFailInner1() = catchFailInner() == [2,3,4];

// targeted fail, fail in a default catch

int catchFailOuter() { for(int i <- [1,2]) { L: if(true) { try { throw i; } catch 1: { fail L; } catch _: return i; } } return 0; }
int catchFailFun(int n) { try { throw n; } catch: fail; }
default int catchFailFun(int n) = -n;
test bool catchFailDefault1() = catchFailFun(3) == -3;
int catchFailDefaultNext(int n) { try { throw n; } catch 3: fail; catch: fail; }
default int catchFailDefaultNext(int n) = -n;
test bool catchFailDefault2() = catchFailDefaultNext(3) == -3;
@ignoreInterpreter{a fail with a label is handled by the catch}
test bool catchFailLabeled() = catchFailOuter() == 2;
void catchFailVoid() { try { throw 5; } catch int _: fail; }
test bool catchFailVoid1() { try { catchFailVoid(); } catch 5: return true; return false; }
test bool catchFailRuntime() { try { try { [1][3]; } catch IndexOutOfBounds(_): fail; } catch IndexOutOfBounds(int i): return i == 3; return false; }
test bool catchFailClosure() { f = int() { try { throw 5; } catch int _: fail; }; try { f(); } catch 5: return true; return false; }
bool catchFailBool(int _) { try { throw 5; } catch int _: fail; }
test bool catchFailBool1() { try { return !catchFailBool(0); } catch 5: return true; }

list[int] catchFailComplete(value v) {
    r = [];
    try { throw v; }
    catch int n: { r += 1; if(n == 1) r += 2; else fail; r += 3; }
    catch e2([*_, int x, *_]): { r += x; if(x == 2) r += 20; else fail; r += 30; }
    catch int _: r += 4;
    return r + 5;
}
test bool catchFailComplete1() = catchFailComplete(1) == [1,2,3,5];
test bool catchFailComplete2() = catchFailComplete(2) == [1,4,5];
test bool catchFailComplete3() = catchFailComplete(e2([1,2,3])) == [1,2,20,30,5];
test bool catchFailComplete4() { try { catchFailComplete(e2([1,3])); } catch e2([1,3]): return true; return false; }

// a handler that always applies ends the search, a variable that already has a value is compared

test bool catchBareVar1() { int k = 0; try { throw 5; } catch e: k = 1; return k == 1; }
test bool catchBareVarOrder() { int k = 0; try { throw 5; } catch e: k += 1; catch int _: k += 10; return k == 1; }
test bool catchWildOrder() { int k = 0; try { throw 5; } catch _: k += 1; catch int _: k += 10; return k == 1; }
test bool catchDefaultOrder() { int k = 0; try { throw 5; } catch: k += 1; catch int _: k += 10; return k == 1; }
test bool catchBoundVar1() { value e = 4; int k = 0; try { throw 5; } catch e: k += 1; catch int _: k += 10; return k == 10; }
test bool catchBoundVar2() { value e = 5; int k = 0; try { throw 5; } catch e: k += 1; catch int _: k += 10; return k == 1; }
test bool catchBoundVar3() { int e = 5; int k = 0; try { throw "a"; } catch e: k += 1; catch str _: k += 10; return k == 10; }
test bool catchBareVarValue() { value k = 0; try { throw 5; } catch e: k = e; return k == 5; }
test bool catchValueVarOrder() { int k = 0; try { throw 5; } catch value _: k += 1; catch int _: k += 10; return k == 1; }
