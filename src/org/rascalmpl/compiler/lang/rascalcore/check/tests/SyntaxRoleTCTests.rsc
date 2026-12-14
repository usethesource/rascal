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
module lang::rascalcore::check::tests::SyntaxRoleTCTests

import lang::rascalcore::check::tests::StaticTestingUtils;

private str exampleGrammar
   = "lexical Z = [a-z]+;
     'syntax A = \"a\" | \"b\" \"b\";
     'layout L = [\\ ]*;
     'syntax E = \"e\"; 
     'data A = a();
     'data E = e();
     '";

test bool MiniTest() = checkModuleOK(
   "module MiniTest
   '  data E = e();
   '  data[E] exData = e();
   '"
);

test bool MiniTest2() = unexpectedTypeInModule(
   "module MiniTest2
   '  syntax E = \"foo\";
   '  data E = e();
   '  E exData = e(); // E is not uniquely resolvable
   '"
);

test bool MiniTest3() = unexpectedTypeInModule(
   "module MiniTest2
   '  syntax E = \"foo\";
   '  data E = e();
   '  E exData = (E) `foo`; // E is not uniquely resolvable
   '"
);


test bool OverloadingTest1()         = checkModuleOK(
   "module OverloadingTest1
   '  syntax E = \"foo\";
   '  data E = e();
   '  data[E] ex1 = e(); // e() should have type data[E] not syntax[E]
   ");

test bool OverloadingTest2()         = checkModuleOK(
   "module OverloadingTest2
   '  syntax E = \"e\";
   '  data E = e();
   '  syntax[E] ex2 = (E) `e`;
   ");

test bool OverloadingTest3()         = unexpectedTypeInModule(
   "module OverloadingTest3
   '  syntax E = \"e\";
   '  data E = e();
   '  syntax[E] ex2 = e(); // this is not a compatible assignment
   ");

test bool OverloadingTest4()         = unexpectedTypeInModule(
   "module OverloadingTest4
   '  syntax E = \"e\";
   '  data E = e();
   '  data[E] ex2 = (E) `e`; // this is not a compatible assignment
   ");

test bool TestSimpleModificationOfRoles() = checkModuleOK(
   "module TestSimpleModificationOfRoles
   '  <exampleGrammar>
   '  data[E] exData = e();
   '  syntax[E] exSyntax = (E) `e`;
   "
);

test bool NoGenericUseOfModifiers()         = checkModuleOK(
   "module NoGenericUseOfModifiers
   '  syntax E = \"e\";
   '  data E = e();
   '  data[E] implode(type[data[E]] grammar, syntax[E] tree) = e();
   '  data[E] example = implode(#data[E], [E] \"e\");
   ");

test bool GenericUseOfModifiers()         = checkModuleOK(
   "module GenericUseOfModifiers
   '  syntax E = \"e\";
   '  data E = e();
   '  data[E] tst = e();
   '  data[&T] id(data[&T] a, syntax[&T] b) = a;
   '  data[E] example = id(e(), (E) `e`);
   ");

test bool WrongGenericUseOfModifiers1()         = unexpectedTypeInModule(
   "module GenericUseOfModifiers
   '  &T id(data[&T] a, syntax[&T] _b) = a; // return type is unmodified
   ");

test bool WrongGenericUseOfModifiers2()         = unexpectedTypeInModule(
   "module GenericUseOfModifiers
   '  syntax E = \"e\";
   '  data E = e();
   '  &T id(data[&T] a, syntax[&T] _b) = a; // return type is unmodified
   '  data[E] example = id(e(), (E) `e`);
   ");


test bool ParameterizedADTAsModifierParameter() = checkModuleOK(
   "module ParameterizedADTAsModifierParameter
   '  data Box[&T] = box(&T content);
   '  data[Box[int]] f(data[Box[int]] b) = b;
   '  data[Box[&T]] unbox(data[Box[&T]] b) = b;
   '  int x = unbox(box(1)).content;
   '  data[data[Box[str]]] nested = box(\"s\");
   ");

test bool WrongParameterizedADTAsModifierParameter1() = unexpectedTypeInModule(
   "module WrongParameterizedADTAsModifierParameter1
   '  data Box[&T] = box(&T content);
   '  data[Box[int]] b = box(\"x\"); // Box[str] is not a subtype of Box[int]
   ");

test bool WrongParameterizedADTAsModifierParameter2() = unexpectedTypeInModule(
   "module WrongParameterizedADTAsModifierParameter2
   '  data Box[&T] = box(&T content);
   '  data[Box[int,int]] b = box(1); // wrong number of type parameters
   ");

test bool NonSyntaxParameterCanNotBeModifiedToSyntax1() = unexpectedTypeInModule(
   "module NonSyntaxParameterCanNotBeModifiedToSyntax1
   '  data Box[&T] = box(&T content);
   '  void f(lexical[Box[str]] _) { }
   ");

test bool NonSyntaxParameterCanNotBeModifiedToSyntax2() = unexpectedTypeInModule(
   "module NonSyntaxParameterCanNotBeModifiedToSyntax2
   '  data Box[&T] = box(&T content);
   '  void f(data[lexical[Box[str]]] _) { }
   ");
