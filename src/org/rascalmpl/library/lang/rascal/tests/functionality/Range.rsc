 module lang::rascal::tests::functionality::Range
  
  /*******************************************************************************
   * Copyright (c) 2009-2015 CWI
   * All rights reserved. This program and the accompanying materials
   * are made available under the terms of the Eclipse Public License v1.0
   * which accompanies this distribution, and is available at
   * http://www.eclipse.org/legal/epl-v10.html
   *
   * Contributors:
  
   *   * Tijs van der Storm - Tijs.van.der.Storm@cwi.nl
   *   * Paul Klint - Paul.Klint@cwi.nl - CWI
  *******************************************************************************/
  
// rangeInt
  
test bool rangeInt1() = [1..1] == []; 
test bool rangeInt2() = [1..-1] == [1, 0]; 
test bool rangeInt3() = [1..0] == [1]; 
test bool rangeInt4() = [1..2] == [1]; 
test bool rangeInt5() = [1..5] == [1,2,3,4]; 
test bool rangeInt6() = [1, 3..10] == [1, 3, 5, 7, 9 ]; 
test bool rangeInt7() = [1, -2 .. -5] == [1, -2]; 

// rangeNum
  
test bool rangeNum1() {{num n1 = 1; return [n1..n1] == []; }}
test bool rangeNum2() {{num n1 = 1; num n2 = 2; return [n1..n2] == [1]; }}
test bool rangeNum3() {{num n1 = 1; num n5 = 5; return [n1..n5] == [1,2,3,4]; }}
test bool rangeNum4() {{num n1 = 1; num n3 = 3; num n10 = 10; return [n1, n3..n10] == [1, 3, 5, 7, 9 ]; }}
  
// rangeReals
  
test bool rangeReals1() = [1.0 .. .1] == [1.0]; 
test bool rangeReals2() = [1.0 .. 1.0] == []; 
test bool rangeReals3() = [1.0 .. 5.0] == [1.0, 2.0, 3.0, 4.0]; 
test bool rangeReals4() = [1.0 .. 5.5] == [1.0, 2.0, 3.0, 4.0, 5.0]; 
test bool rangeReals5() = [1.0,1.5 .. 2.0] == [1.0, 1.5]; 
test bool rangeReals6() = [1.0, -2.0 .. -10.0] == [1.0, -2.0, -5.0, -8.0]; 
  	
// rangeMixed
  
test bool rangeMixed1() = [1 .. 1.0] == []; 

@ignoreCompiler{Different behaviour}
test bool rangeMixed2a() = [1 .. .1] == [1.]; 
@ignoreInterpreter{Different behaviour}
test bool rangeMixed2b() = [1 .. .1] == [1.0]; 

@ignoreCompiler{Different behaviour}
test bool rangeMixed3a() = [1 .. 5.0] ==  [1.,2.0,3.0,4.0]; 
@ignoreInterpreter{Different behaviour}
test bool rangeMixed3b() = [1 .. 5.0] ==  [1.0,2.0,3.0,4.0]; 

@ignoreCompiler{Different behaviour}
test bool rangeMixed4a() = [1 .. 5.5] == [1.,2.0,3.0,4.0,5.0];
@ignoreInterpreter{Different behaviour} 
test bool rangeMixed4b() = [1 .. 5.5] == [1.0,2.0,3.0,4.0,5.0]; 

@ignoreCompiler{Different behaviour}
test bool rangeMixed5a() = [1 ,1.5 .. 2.0] == [1., 1.5]; 
@ignoreInterpreter{Different behaviour} 
test bool rangeMixed5b() = [1 ,1.5 .. 2.0] == [1.0, 1.5]; 

test bool rangeMixed6() = [1 ,1.5 .. 3] == [1, 1.5, 2.0, 2.5]; 
test bool rangeMixed7() = [1.0, -2 .. -10.0] == [1.0, -2.0, -5.0, -8.0]; 
  	
alias nat = int;
  	
test bool aliased1() {
    nat x = 0; nat y = 3; return [i|int i <- [x..y]]==[0..3];
}

// assign to a variable that enumerates a range

test bool rangeAssign1() { list[int] r = []; for(int i <- [1..4]) { i += 5; r += i; } return r == [6,7,8]; }
test bool rangeAssign2() { list[int] r = []; for(int i <- [4..1]) { r += i; i = 0; } return r == [4,3,2]; }
test bool rangeAssign3(){ list[int] r = []; int n = 7; for(int i <- [1,3..n]) { r += i; i = 100; } return r == [1,3,5]; }

// use a variable that enumerates a range in a visit

int rangeBound(int n) = n;
test bool rangeVisitVar() { list[int] r = []; int n = rangeBound(3); for(int i <- [1..n]) { visit([10]) { case int k: r += k + i; } } return r == [11,12]; }
test bool rangeVisitStep() { list[int] r = []; for(int i <- [1,3..rangeBound(6)]) { visit([10]) { case int k: r += k + i; } } return r == [11,13,15]; }
test bool rangeVisitDown() { list[int] r = []; for(int i <- [3..rangeBound(0)]) { visit([10]) { case int k: r += k + i; } } return r == [13,12,11]; }
test bool rangeVisitReal() { list[num] r = []; for(num i <- [1.0..3]) { visit([10]) { case int k: r += k + i; } } return r == [11.0,12.0]; }
test bool rangeVisitNested() { list[int] r = []; for(int i <- [1..3], int j <- [i..3]) { visit([10]) { case int k: visit([100]) { case int m: r += k * i + m * j; } } } return r == [110,210,220]; }
test bool rangeVisitReplace() { list[int] r = []; for(int i <- [1..3]) { r += visit([10]) { case int k => k + i }; } return r == [11,12]; }
test bool rangeVisitAssign() { list[int] r = []; for(int i <- [1..4]) { i += 5; visit([10]) { case int k: r += k + i; } } return r == [16,17,18]; }
test bool rangeAssignInVisit() { list[int] r = []; for(int i <- [1..4]) { visit([10]) { case int k: i += k; } r += i; } return r == [11,12,13]; }
test bool rangeVisitIf() { list[int] r = []; if(int i <- [1..4], i > 2) { visit([10]) { case int k: r += k + i; } } return r == [13]; }
test bool rangeVisitWhile() { list[int] r = []; int n = 0; while(int i <- [1..4], i > n) { visit([10]) { case int k: r += k + i; } n += 1; } return r == [11,12,13]; }
test bool rangeVisitComp() = [ visit(10) { case int k => k + i } | int i <- [1..3] ] == [11,12];
test bool rangeVisitSetComp() = { visit(10) { case int k => k + i } | int i <- [1..3] } == {11,12};
test bool rangeVisitReducer() = ( 0 | it + visit(10) { case int k => k + i } | int i <- [1..3] ) == 23;
test bool rangeAny() = any(int i <- [1..4], 12 == visit(10) { case int k => k + i });
test bool rangeAll() = all(int i <- [1..4], 10 < visit(10) { case int k => k + i });
test bool rangeVisitContinue() { list[int] r = []; for(int i <- [1..4]) { if(i == 2) continue; visit([10]) { case int k: r += k + i; } } return r == [11,13]; }
test bool rangeVisitFail() { list[int] r = []; for(int i <- [1..4]) { visit([10]) { case int k: { r += k + i; fail; } } if(i == 2) fail; r += i; } return r == [11,1,12,2,13,3]; }
str rangeTemplate() = "<for(int i <- [1..3]) {><visit(10) { case int k => k + i }>,<}>";
test bool rangeVisitTemplate() = rangeTemplate() == "11,12,";
test bool rangeVisitPattern() { list[int] r = []; for(i <- [1..3]) { visit([1,2,1]) { case i: r += i; } } return r == [1,1,2]; }
