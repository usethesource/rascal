@license{
Copyright (c) 2018-2025, NWO-I CWI, Swat.engineering and Paul Klint
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
this list of conditions and the following disclaimer.

2. Redistributions in binary form must reproduce the above copyright notice,
this list of conditions and the following disclaimer in the documentation
and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
}
@bootstrapParser
module lang::rascalcore::check::tests::CallTCTests

import lang::rascalcore::check::tests::StaticTestingUtils;

test bool testUninit1() = undeclaredVariable("zap(1,2);");

test bool CallError2() = argumentMismatchInModule("
	module CallError2
		int f(int n) {return 2*n;}
		int main() = f(\"abc\");
	");
test bool CallError3() = undeclaredVariable("zip::zap(1,2);");

test bool CallError4() = unexpectedType("zap = 10; zap(1,2);"); 
 
test bool CallError5() = unexpectedType("int f() {return \"a\";}");	

test bool CallError6() = unexpectedType("int f(){ }");
  
test bool CallError8() = undeclaredVariableInModule("
	module CallError8
		int f(int n) {return n;}
		void main() { f(undef); }
	");

test bool KeywordError1() = argumentMismatchInModule("
	module KeywordError1
		int incr(int x, int delta=1) = x + delta;	
		int main() = incr(delta=3);
	");
  	
test bool KeywordError2() = argumentMismatchInModule("
	module KeywordError2
		int incr(int x, int delta=1) = x + delta;
		int main() = incr(1,3);
	");

test bool KeywordError3() = argumentMismatchInModule("
	module KeywordError3
		int incr(int x, int delta=1) = x + delta;
		int main() = incr(1,delta=\"a\");
	");

test bool KeywordError4() = argumentMismatchInModule("
	module KeywordError4
		int incr(int x, int delta=1) = x + delta;
		int main() = incr(3,d=5);
	");
  
test bool KeywordError5() = argumentMismatchInModule("
	module KeywordError5
		int add1(int x) = x + 1;
		int main() = add1(3,delta=5);
	");
  	
test bool KeywordInConstructorError1() = argumentMismatchInModule("
	module KeywordInConstructorError1
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D1 main() = d1();
	");
  	
test bool KeywordInConstructorError2() = argumentMismatchInModule("
	module KeywordInConstructorError2
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D main() = d(y=4);
	");

test bool KeywordInConstructorError3() = argumentMismatchInModule("
	module KeywordInConstructorError3
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D main() = d(1,4);
	");
  	
test bool KeywordInConstructorError4() = argumentMismatchInModule("
	module KeywordInConstructorError4
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D main() = d(1,y=\"a\");
	");

test bool KeywordInConstructorError5() = argumentMismatchInModule("
	module KeywordInConstructorError5
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D main() = d(1,z=4);
	");
  	
test bool KeywordInConstructorError6() = argumentMismatchInModule("
	module KeywordInConstructorError6
		data D = d(int x, int y = 3);
		data D1 = d1(int x);
		D1 main() = d1(1,y=4);
	");

test bool FunctionParameter() = checkModuleOK("
	module FunctionParameter
		data TYPESET = SET(str name) | SUBTYPES(TYPESET tset) | INTERSECT(set[TYPESET] tsets);
		TYPESET simp(TYPESET  ts) = ts;
		bool testSimp(TYPESET ats, TYPESET (TYPESET  ts) aSimp) = ats == aSimp(ats);
		bool main() = testSimp(SET(\"a\"), simp);
	");

// Overloaded functions with different numbers of parameters as function value

str differentArities = "
    str h(int _) = \"one\";
    str h(int _, int _) = \"two\";
    str p(int _) = \"p\";
    str use(str(int) g) = g(1);
    data D = d(str(int) f) | e(str(int) f = p);
    str kw(str(int) f = p) = f(1);
    data C = c(int i) | c(int i, int j);
    C useC(C(int) g) = g(1);
    ";

bool functionValueNotOk(str name, str decl)
    = checkModuleAndFilter("module <name>\n<differentArities>\n<decl>",
                           ["Overloaded function _ cannot be used as value of type _, since its alternatives have different numbers of parameters"]);

bool functionValueOk(str name, str decl)
    = checkModuleOK("module <name>\n<differentArities>\n<decl>");

test bool functionValueNotOkArgument() = functionValueNotOk("FunctionValueNotOkArgument", "str main() = use(h);");
test bool functionValueNotOkBrackets() = functionValueNotOk("FunctionValueNotOkBrackets", "str main() = use((h));");
test bool functionValueNotOkConditional() = functionValueNotOk("FunctionValueNotOkConditional", "str main(bool b) = use(b ? h : p);");
test bool functionValueNotOkConstructor() = functionValueNotOk("FunctionValueNotOkConstructor", "C main() = useC(c);");
test bool functionValueNotOkConstructorArgument() = functionValueNotOk("FunctionValueNotOkConstructorArgument", "D main() = d(h);");
test bool functionValueNotOkKeywordArgument1() = functionValueNotOk("FunctionValueNotOkKeywordArgument1", "str main() = kw(f=h);");
test bool functionValueNotOkKeywordArgument2() = functionValueNotOk("FunctionValueNotOkKeywordArgument2", "D main() = e(f=h);");
test bool functionValueNotOkKeywordDefault() = functionValueNotOk("FunctionValueNotOkKeywordDefault", "str main(str(int) f = h) = f(1);");
test bool functionValueNotOkInitializer() = functionValueNotOk("FunctionValueNotOkInitializer", "str main() { str(int) g = h; return g(1); }");
test bool functionValueNotOkAssignment() = functionValueNotOk("FunctionValueNotOkAssignment", "str main() { str(int) g = p; g = h; return g(1); }");
test bool functionValueNotOkReturn1() = functionValueNotOk("FunctionValueNotOkReturn1", "str(int) main() = h;");
test bool functionValueNotOkReturn2() = functionValueNotOk("FunctionValueNotOkReturn2", "str(int) main() { return h; }");
test bool functionValueNotOkVarArgs() = functionValueNotOk("FunctionValueNotOkVarArgs", "str v(int _) = \"one\"; default str v(int _, str _...) = \"more\"; str main() = use(v);");

test bool functionValueOkSameArity() = functionValueOk("FunctionValueOkSameArity", "str s(int _) = \"int\"; str s(str _) = \"str\"; str main() = use(s);");
test bool functionValueOkValue() = functionValueOk("FunctionValueOkValue", "str val(value _) = \"val\"; str main() { value v = h; return val(h); }");
test bool functionValueOkTypeParameter() = functionValueOk("FunctionValueOkTypeParameter", "str poly(&T _) = \"poly\"; str main() = poly(h);");
test bool functionValueOkInferredVariable() = functionValueOk("FunctionValueOkInferredVariable", "str main() { g = h; return g(1) + g(1, 2); }");
test bool functionValueOkClosure() = functionValueOk("FunctionValueOkClosure", "str main() = use(str(int n) { return h(n); });");
test bool functionValueOkCallResult() = functionValueOk("FunctionValueOkCallResult", "str(int) mk(int _) = p; str(int,int) mk(str _) = str(int _, int _) { return \"q\"; }; str main() = use(mk(1));");
