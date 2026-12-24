@license{
  Copyright (c) 2009-2020 CWI
  All rights reserved. This program and the accompanying materials
  are made available under the terms of the Eclipse Public License v1.0
  which accompanies this distribution, and is available at
  http://www.eclipse.org/legal/epl-v10.html
}
module lang::rascal::tests::functionality::KeywordParameter

str f(int i, str k = "empty", int j = 0) {
    k = k + "; bbb";
    j = j - 1;
    return "<i>, <j>, <k>";
}

test bool keywordParam10() = f(0) == "0, -1, empty; bbb";
test bool keywordParam11() = f(0, k = "aaa") == "0, -1, aaa; bbb";
test bool keywordParam12() = f(0, j = 100) == "0, 99, empty; bbb";
test bool keywordParam13() = f(0, j = 100, k = "aaa") == "0, 99, aaa; bbb";

test bool keywordParam2(){ 
  	int incr(int x, int delta = 1) = x + delta;
  	return incr(3) == 4 && incr(3, delta = 2) == 5;
}

test bool keywordParam3(){ 
	int sum(int x = 0, int y = 0) = x + y;
  	return sum() == 0 
  	       && sum(x = 5, y = 7) == 5 + 7 
  	       && sum(y = 7, x = 5) == 5 + 7;
}

// delta is unused on purpose for testing purposes
int f4(int _, int delta = 0) = g4();

int g4() = h4();

int h4(int delta = 1) {
    return delta; 
}

test bool keywordParam4(){ 
    return f4(0,delta = 5) == 1;
}

data Point = point(int i, str color = "red");

// color and print are unused on purpose for testing
public tuple[Point,Point] f5(int i, str color = "green", bool print = false) = <point(i),point(i + 1,color = "blue")>;

test bool keywordParam5() {
    return <f5(0,print = true), f5(1,color = "grey")> == 
     <<point(0),point(1,color="blue")>,<point(1),point(2,color="blue")>>;
}

data Figure (str fillColor = "white")  =  emptyFigure();

test bool keywordParam6() = emptyFigure().fillColor == "white";

str f7(int i, int j, str k = "<i>, <j>") = k;

test bool keywordParam71() = f7(1,2) == "1, 2";
test bool keywordParam72() = f7(3,4) == "3, 4";
test bool keywordParam73() = f7(1,3, k = "1 + 3") == "1 + 3";

// delta is unused on purpose
int f8(int i, int delta = 100 + i) = g8();

int g8() = h8(665);

int h8(int step, int delta = 1 + step) {
    return delta; 
}
test bool keywordParam81() = f8(0,delta = 999) == 666;
test bool keywordParam82() = f8(100) == 666;

data F9 = f9(int i, int delta = 100);

test bool keywordParam9() {
    return f9(0).delta == 100;
}

data F10 = f10(int i, int delta = 100);

test bool keywordParam91() {
    return f10(0,delta=1).delta == 1;
}

test bool keywordParam92(){
	bool f11(bool c = false){
		bool g11(){
			return c;
		}
		return g11();
	}
	return f11() == false;
}

test bool keywordParam93(){
	bool f12(bool c = false){
		void g12(){
			c = true;
		}
		g12();
		return c;
	}
	return f12() == true;
}

// Keyword parameters that are shared with (and possibly assigned by) inner functions and closures

test bool keywordParam94(){
    int f(int c = 1){
        g = int() { return c; };
        return g();
    }
    return f() == 1 && f(c=5) == 5;
}

test bool keywordParam95(){
    bool f(bool c = false){
        h = void() { c = true; };
        h();
        return c;
    }
    return f() == true;
}

test bool keywordParam96(){
    int f(int c = 1){
        int g() = c;
        c = 2;
        return g();
    }
    return f() == 2;
}

test bool keywordParam97(){
    int f(int c = 1){
        int g(){
            int h(){
                c = 3;
                return c;
            }
            return h();
        }
        x = g();
        return x + c;
    }
    return f() == 6;
}

test bool keywordParam98(){
    bool f(bool c = true){
        void g(){
            c = false;
        }
        g();
        return c;
    }
    return f(c=true) == false;
}

test bool keywordParam99(){
    int f(int c = 1){
        int g(int d = 10){
            c += d;
            return c;
        }
        y = g();
        z = g(d=5);
        return y + z + c;
    }
    return f() == 11 + 16 + 16;
}

test bool keywordParam100(){
    int f(int c = 1, int e = 2){
        int g() = c + e;
        c = 10;
        return g() + e;
    }
    return f(e=3) == 16;
}

test bool keywordParam101(){
    int f13(int c = 10){
        int g13(int d = 100){
            return c + d;
        }
        return g13();
    }
    return f13() == 110;
}

test bool keywordParam102(){
    int f14(int c = 10){
        int g14(int d = 100){
            return c + d;
        }
        return g14();
    }
    return f14(c=11) == 111;
}

test bool keywordParam103(){
    int f15(int c = 10){
        int g15(int d = 100){
            return c + d;
        }
        return g15();
    }
    return f15(c=11) == 111;
}

test bool keywordParam104(){
    int f16(int c = 10){
        int g16(int d = 100){
            return c + d;
        }
        return g16(d=200);
    }
    return f16(c=11) == 211;
}

test bool keywordParam105(){
    int f17(int c = 10){
        int g17(int c = 100){
            return c;
        }
        return g17(c=200);
    }
    return f17(c=11) == 200;
}

test bool keywordParam106(){
    int f18(int c = 10){
        int h18(){
            int g18(int d = 100){
                return c + d;
            }
            return g18(d=200);
        }
        return h18();
    }
    return f18(c=11) == 211;
}

test bool keywordParam107(){
    int f19(int c = 10){
        int h19(){
            int g19(int c = 1, int d = 100){
                return c + d;
            }
            return g19(d=200);
        }
        return h19();
    }
    return f19(c=11) == 201;
}

test bool keywordParam108(){
    int f20(int c = 10){
        int h20(){
            int g20(int c = 1, int d = c * 100){
                return c + d;
            }
            return g20(c=2);
        }
        return h20();
    }
    return f20(c=11) == 202;
}

data X(int y = 1) = xx(int z = 0);
data X(int yy = 2) = xx(int u);
data X(int yyy = 3);

test bool sharedKWParams1() = xx().y == 1;
test bool sharedKWParams2() = xx().yy == 2;
test bool sharedKWParams3() = xx().yyy == 3;

// has 
data F11(int y = 1) = d11(int n, real r = 1.5) | d11(str s, bool b = true) | d11(int n, str s);

test bool has1() = d11(0) has n;
test bool has2() = d11(0) has r;
test bool has3() = d11(0) has y;
test bool has4() = !(d11(0) has s);
test bool has5() = !(d11(0) has b);

test bool has6() = d11("abc") has s;
test bool has7() = d11("abc") has b;
test bool has8() = d11("abc") has y;
test bool has9() = !(d11("abc") has n);
test bool has10() = !(d11("abc") has r);

test bool has11() = d11(0, "abc") has n;
test bool has12() = d11(0, "abc") has s;
test bool has13() = d11(0, "abc") has y;
test bool has14() = !(d11(0, "abc") has r);
test bool has15() = !(d11(0, "abc") has b);

// when

int f13(int n, str s = "") = n when s == "";
int f13(int n, str s = "") = -n when s != "";

test bool when1() = f13(10) == 10;
test bool when2() = f13(10, s="a") == -10;

data E[&T] = e(&T t, int j = 0);

test bool parametrizedDataTypeWithKwParam() = e(1).j == 0 && e(1,j=2).j == 2;

// static types

data GGG = ggg(rel[int a, int b] r = {<1,2>});

test bool fieldsNamesOfKeywordParametersIssue1851() {
    ax = ggg();
    return ax.r.a == {1};
}

// Keyword parameters used in closures

test bool keywordParameterInClosure1(){
    int f(int n, int(int) fun) = n + fun(n);

    int g(int d = 3){
        return f(7, int(int x) { return x + d; });
    }
    return g(d = 5) == 19;
}

test bool keywordParameterInClosure2(){
    int f(int n, int(int) fun) = n + fun(n);

    int g(int n, int d = 2 * n){
        return f(n, int(int x) { return x + d; });
    }
    return g(7) == 28;
}

test bool keywordParameterInClosure3(){
    int f(int n, int(int) fun) = n+ fun(n);

    int g(int n, int d = 2 * n){
        return f(n, int(int x) { return x + d; });
    }
    return g(7, d=5) == 19;
}

// Using keyword parameters in inner functions


int outer1(int t, int tabSize=4){
    int rec(int t) = t + tabSize  when t > 10;
    default int rec(int t) = t;
    return rec(t);
}

test bool outer1_1() = outer1(1) == 1;
test bool outer1_11() = outer1(11) == 15;
test bool outer1_11_kw() = outer1(11, tabSize=40) == 51;

int outer2(int t, int tabSize=4){
    int rec(int t, int innerKwp = 5) = t + tabSize + innerKwp when t > 10;
    default int rec(int t) = t;
    return rec(t);
}

test bool outer2_1() = outer2(1) == 1;
test bool outer2_11() = outer2(11) == 20;
test bool outer2_11_kw() = outer2(11, tabSize=40) == 56;

int outer3(int t, int tabSize=4){
    int rec(int t){
        int rec_inner(int t) = t + tabSize  when t > 10;
        default int rec_inner(int t) = t;
        return rec_inner(t);
    }
    return rec(t);
}

test bool outer3_1() = outer3(1) == 1;
test bool outer3_11() = outer3(11) == 15;
test bool outer3_11_kw() = outer3(11, tabSize=40) == 51;


int outer4(int t, int tabSize=4){
    int rec(int t){
        int rec_inner(int t, int innerKwp = 5) = t + tabSize + innerKwp  when t > 10;
        default int rec_inner(int t) = t;
        return rec_inner(t);
    }
    return rec(t);
}

test bool outer4_1() = outer4(1) == 1;
test bool outer4_11() = outer4(11) == 20;
test bool outer4_11_kw() = outer4(11, tabSize=40) == 56;


int outer5(int t, int tabSize=4){
    int rec(int t){
        int rec_inner(int t, int innerKwp = 5) = t + tabSize + innerKwp  when t > 10;
        default int rec_inner(int t) = t;
        return rec_inner(t, innerKwp = 50);
    }
    return rec(t);
}

test bool outer5_1() = outer5(1) == 1;
test bool outer5_11() = outer5(11) == 65;
test bool outer5_11_kw() = outer5(11, tabSize=40) == 101;

test bool nestedFunctionCallUsesOuterKeywordParameter(){
  bool z(bool x, bool b = x
  ) {
    default bool f(int _) = false;
    bool f(1)             = b;  // use of keyword parameter

    bool intermediate(int n) = f(n);
  
    return intermediate(1);
  }
  return z(true);
}


data WorkspaceInfo(rel[int a, int b] defines = {}) = workspaceInfo();

@synopsis{a test for issue #2049}
test bool staticTypesOfCommonKeywordDefaults() {
    ws = workspaceInfo();
    return ws.defines<b,a> == {};
}

// Module variables in the default expressions of keyword fields

int kwGlobal = 10;

data KWG(int common = kwGlobal, int commonSum = common + kwGlobal)
    = kwg(int n, int own = kwGlobal, int sum = n + kwGlobal + own, list[int] elems = [ kwGlobal + i | i <- [0..n] ])
    ;

data KWGShadow = kwgShadow(int kwGlobal, int own = kwGlobal);

test bool moduleVarInCommonDefault() = kwg(1).common == 10;
test bool moduleVarInCommonDefaultWithField() = kwg(1).commonSum == 20 && kwg(1, common = 1).commonSum == 11;
test bool moduleVarInConstructorDefault() = kwg(1).own == 10;
test bool moduleVarInConstructorDefaultWithFields() = kwg(1).sum == 21 && kwg(1, own = 2).sum == 13;
test bool moduleVarInComprehensionInDefault() = kwg(2).elems == [10, 11];
test bool moduleVarInDefaultOverridden() = kwg(1, own = 3).own == 3 && kwg(1, common = 4).common == 4;
test bool moduleVarInDefaultNotSet() = !(kwg(1).own?) && !(kwg(1).common?);
test bool fieldShadowsModuleVarInDefault() = kwgShadow(5).own == 5;

test bool moduleVarInDefaultIsEvaluatedOnAccess() {
    v = kwg(1);
    old = kwGlobal;
    kwGlobal = 100;
    result = v.own == 100 && v.common == 100;
    kwGlobal = old;
    return result;
}

// A field of one constructor is not visible in the default expressions of its siblings

int kwSib = 10;

data KWS1 = kws1a(int own = kwSib) | kws1b(int kwSib, int own = kwSib);
data KWS2 = kws2a(int kwSib) | kws2b(int own = kwSib);
data KWS3 = kws3a(int kwSib = 5) | kws3b(int own = kwSib + 1, list[int] elems = [ kwSib + i | i <- [0..2] ]);
data KWS4 = kws4a(int n, int own = n + 1) | kws4b(int n, int own = n + 2) | kws4c(int m, int n = 3, int own = n + m);
data KWS5(int common = kwSib, list[int] commons = [ kwSib | _ <- [0..2] ]) = kws5a(int kwSib);
data KWS6(int common = 1) = kws6a(int own = common + 1) | kws6b(int n, int own = common + n);
data KWS7 = kws7a(int kwSib = 1) | kws7b(KWS7 sub = kws7a(kwSib = 2), int own = kws7a(kwSib = 3).kwSib + kwSib);

test bool siblingField1() = kws1a().own == 10 && kws1b(5).own == 5;
test bool siblingField2() = kws2b().own == 10;
test bool siblingKeywordField() = kws3b().own == 11 && kws3b().elems == [10, 11];
test bool siblingsWithSameField() = kws4a(1).own == 2 && kws4b(1).own == 3 && kws4c(1).own == 4 && kws4c(1, n = 5).own == 6;
test bool constructorFieldInCommonDefault() = kws5a(5).common == 10 && kws5a(5).commons == [10, 10];
test bool commonFieldInConstructorDefault() = kws6a(common = 5).own == 6 && kws6b(2, common = 5).own == 7;
test bool siblingCallInDefault() = kws7b().sub.kwSib == 2 && kws7b().own == 13;
