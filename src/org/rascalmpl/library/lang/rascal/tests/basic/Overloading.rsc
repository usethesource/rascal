module lang::rascal::tests::basic::Overloading
 
import List;
import Set;

test bool overloading1(){
	int f(0) = -1;
	default int f(int n) = n;
	
	int f("0") = -2;
	default int f(str s) = -3;
	
	int f(int n, str s) = -4;
	
	x = f(0);
	y = f(5);
	k = f("0");
	l = f("5");
	z = f(0,"1");
	return x == -1 && y == 5 && k == -2 && l == -3 && z == -4;
}

test bool overloading2(){
	default int f(int n) = n;
	default int f(str s) = -3;
	
	int f(0) = -1;
	int f("0") = -2;
	
	int f(int n, str s) = -4;

	x = f(0);
	y = f(5);
	k = f("0");
	l = f("5");
	z = f(0,"1");
	return x == -1 && y == 5 && k == -2 && l == -3 && z == -4;
}

data D = d(str s) | d(int n) | d();

@synopsis{triggers issue #1234}
@ignoreCompiler{d(x) is now flagged as type error}
test bool constructorDynamicMatch() {
  value x = 1;
  
  // Due to issue #1234, `d(x)` would throw a MatchFailed() here */
  return d(int i) := d(x) && i == 1;
}

data D3 = d3(str s) | d3(int n) | d3();

D3 d3(0) = d3(-1);
D3 d3("0") = d3("-1");

test bool overloading3a(){
    x = d3(0);
    y = d3("0");
    k = d3(1);
    z = d3("1");
    return <x,y,k,z> == <d3(-1), d3("-1"), d3(1), d3("1")>;
}

@ignoreCompiler{INCOMPATIBILITY: This test is deprecated for compiler -- No more overloading across scopes}
test bool overloading3b(){

	public D d(0) = d(-1);
	public D d("0") = d("-1");

	x = d(0);
	y = d("0");
	k = d(1);
	z = d("1");
	return <x,y,k,z> == <d(-1), d("-1"), d(1), d("1")>;
}

test bool overloadingDynamicCall(){
	int f(0) = -1;
	default int f(int i) = 100 + i;
	
	str f("0") = "- 1";
	default str f(str s) = "100 + <s>";

	x = f;
	y = x("arg");
	z = x(1);
	return <y, z> == <"100 + arg", 101>;
}

data D4 = d4(str s) | d4(int n) | d4();

default D4 d4(str s) = d4();

D4 d4(0) = d4(-1);
D4 d4("0") = d4("-1");

test bool overloadingMatcha(){
    int n = 0;
    if( D4::d4(int v) := d4(0) ) {
        n = v;
    } 
    return n == -1;
}

@ignoreCompiler{INCOMPATIBILITY: This test is deprecated for compiler -- No more overloading across scopes}
test bool overloadingMatchb(){
	default D d(str s) = d();

	D d(0) = d(-1);
	D d("0") = d("-1");

	int n = 0;
	if( D::d(int v) := d(0) ) {
		n = v;
	} 
	return n == -1;
}

test bool overloadingPlusBacktracking1(){
	int f([*int x,*int y]) {
		if(size(x) == size(y)) {
			return -1000;
		}
		fail;
	}
	default int f(list[int] l) = 0;
	
	int g([1,2,3,4,5,6]) {
		return -2000;
	}
	default int g(list[int] l) = -3000;
	
	int h(list[int] _) {
		fail;
	}
	default int h(list[int] l) = -3000;
	
	return <f([1,2,3,4,5,6]), g([1,2,3,4,5,6]), g([1,2,3,4,5]), h([1,2,3,4,5,6]) > ==
		   <-1000,            -2000,            -3000,          -3000>;
}

test bool overloadingPlusBacktracking2(){
	list[int] f([*int x, *int y]) { if(size(x) == size(y)) return x; fail; }
	default list[int] f(list[int] l) = l;

    return f([1,2,3,4]) == [1, 2];
}

test bool overloadingPlusPolymorphism1(){
	int inc(int n) { return n + 1; } 

	return mapper([1, 2, 3], inc) == [2, 3, 4];
}

test bool overloadingPlusPolymorphism2(){
	bool similar(int a, int b) = a % 5 == b % 5;

	return group({1,2,3}, similar) == {{1}, {2}, {3}};
}	

test bool overloadingPlusVarArgs(){

	str f(500) = "500";
	str f(500,"0") = "5000";
	default str f(int n, str strs...) = "<n> + <strs>";

    return f(500) + "; " + f(0) + "; " + f(500,"0") + "; " + f(0,"0","0") + "; " + f(600) + "; " + f(600,"0") ==
           "500; 0 + []; 5000; 0 + [\"0\",\"0\"]; 600 + []; 600 + [\"0\"]";
}

test bool overloadingPlusVarArgsSpecialCase(){
	list[str] f(str strs...) = strs;

    return f(["0","0"]) + f("1","1") ==  ["0","0","1","1"];
}

// Overloading of functions with a fixed and a variable number of arguments

str varArgsA(int _) = "one";
str varArgsA(int _, int _) = "two";
default str varArgsA(int _, str s...) = "more<s>";

test bool varArgsFixed1() = varArgsA(1) == "one" && varArgsA(1,2) == "two";
test bool varArgsFixed2() = varArgsA(1,"a") == "more[\"a\"]";
test bool varArgsFixed3() = varArgsA(1,"a","b") == "more[\"a\",\"b\"]";
test bool varArgsFixed4() = varArgsA(1,["a"]) == "more[\"a\"]";

str varArgsB() = "none";
str varArgsB(str s) = "one<s>";
str varArgsB(str ss...) = "many<ss>";

test bool varArgsNone1() = varArgsB() == "none";
test bool varArgsNone2() = varArgsB("a") == "onea";
test bool varArgsNone3() = varArgsB("a","b") == "many[\"a\",\"b\"]";
test bool varArgsNone4() = varArgsB(["a"]) == "many[\"a\"]";

// Only alternatives with a variable number of arguments

str varArgsC(1, str s...) = "one<s>";
default str varArgsC(int n, str s...) = "i<n><s>";

test bool varArgsOnly1() = varArgsC(1) == "one[]";
test bool varArgsOnly2() = varArgsC(2,"a") == "i2[\"a\"]";
test bool varArgsOnly3() = varArgsC(1,"a","b") == "one[\"a\",\"b\"]";
test bool varArgsOnly4() = varArgsC(2,["a"]) == "i2[\"a\"]";

str varArgsD(value vs...) = "all<vs>" when [_, _, _, *_] := vs;
default str varArgsD(int n, value vs...) = "int<n><vs>";

test bool varArgsOnly5() = varArgsD(1) == "int1[]";
test bool varArgsOnly6() = varArgsD(1,2) == "int1[2]";
test bool varArgsOnly7() = varArgsD(1,2,3) == "all[1,2,3]";
test bool varArgsOnly8() = varArgsD(1,2,3,4) == "all[1,2,3,4]";

// Keyword parameters, type parameters, fail and nested functions

int varArgsK(int n, int m) = n + m;
default int varArgsK(int n, int ms..., int scale = 1) = scale * (n | it + m | m <- ms);
int varArgsK(7) = 70;

test bool varArgsKeyword1() = varArgsK(1,2) == 3 && varArgsK(7) == 70 && varArgsK(6) == 6 && varArgsK(1,2,3) == 6;
test bool varArgsKeyword2() = varArgsK(1,2,3,scale=2) == 12;

&T varArgsT(&T x) = x;
&T varArgsT(&T x, &T _...) = x;

test bool varArgsTypeParameter() = varArgsT(3) == 3 && varArgsT(3,4) == 3;

int varArgsF(0) { fail; }
default int varArgsF(int n, int _...) = n + 5;

test bool varArgsFail() = varArgsF(0) == 5;

test bool varArgsNested(){
    int outer(int a) {
        int f(int b) = a + b;
        default int f(int b, int cs...) = a + b + (0 | it + c | c <- cs);
        return f(1) + f(1,2);
    }
    return outer(10) == 24;
}

@IgnoreCompiler{
Map patterns not supported
}
private bool singletonSetWithMap({()}) = true;

@IgnoreCompiler{
Map patterns not supported
}
private default bool singletonSetWithMap(value _) = false;

@IgnoreInterpreter
@IgnoreCompiler
test bool callSingletonSetWithMap() = singletonSetWithMap({()});

data F = 
         fff(str s, int n)
       | fff(int n, str s)
       ;
       
 int getN1(fff(str s, n)) = n;
 
 int getN2(fff(n, str s)) = n;
 
 test bool overloadedCons1(str s, int n) = getN1(fff(s, n)) == n;
 test bool overloadedCons2(str s, int n) = getN2(fff(n, s)) == n;
 
 

// A default function for a specific constructor is tried after a more general, non-default, function

data OvlDefault = ovlA(int n) | ovlB();

default str ovlDefault(ovlA(_)) = "default";
str ovlDefault(OvlDefault x) = "non-default" when x is ovlA;

test bool overloadDefaultWithConstructor() = ovlDefault(ovlA(1)) == "non-default";
