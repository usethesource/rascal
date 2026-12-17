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
import List;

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

// ---- undeclared target roles: the modifier applies to the unique declaration with the same name

test bool UndeclaredDataTargetRole() = checkModuleOK(
   "module UndeclaredDataTargetRole
   '  syntax E = \"e\";
   '  data[E] f(data[E] x) = x;
   ");

test bool UndeclaredSyntaxTargetRole() = checkModuleOK(
   "module UndeclaredSyntaxTargetRole
   '  data E = e();
   '  syntax[E] f(syntax[E] x) = x;
   ");

test bool UndeclaredLexicalTargetRole() = checkModuleOK(
   "module UndeclaredLexicalTargetRole
   '  syntax E = \"e\";
   '  lexical[E] f(lexical[E] x) = x;
   ");

test bool AmbiguousSourcesForUndeclaredTargetRole() = unexpectedTypeInModule(
   "module AmbiguousSourcesForUndeclaredTargetRole
   '  syntax E = \"e\";
   '  data E = e();
   '  lexical[E] f(lexical[E] x) = x; // both syntax E and data E could be modified to lexical E
   ");

test bool UndeclaredNameInModifier() = undeclaredTypeInModule(
   "module UndeclaredNameInModifier
   '  data[X] f(data[X] x) = x;
   ");

test bool AliasCanNotBeModified() = checkModuleAndFilter(
   "module AliasCanNotBeModified
   '  alias E = int;
   '  syntax[E] f(syntax[E] x) = x;
   ", ["Unable to modify the syntax role of _"]);

test bool AliasCanBeModified() = checkModuleOK(
   "module AliasCanBeModified
   '  data F = f();
   '  alias E = F;
   '  syntax[E] f(syntax[E] x) = x;
   ");


test bool MissingTypeParametersInModifier() = unexpectedTypeInModule(
   "module MissingTypeParametersInModifier
   '  data Box[&T] = box(&T content);
   '  data[Box] f(data[Box] x) = x;
   ");

// ---- undeclared target roles for parameterized types

test bool UndeclaredSyntaxTargetRoleForParameterizedADT() = checkModuleOK(
   "module UndeclaredSyntaxTargetRoleForParameterizedADT
   '  syntax E = \"e\";
   '  data Box[&T] = box(&T content);
   '  syntax[Box[E]] f(syntax[Box[E]] x) = x;
   ");

test bool DeclaredTargetRoleForParameterizedTypeIsPreferred() = checkModuleOK(
   "module DeclaredTargetRoleForParameterizedTypeIsPreferred
   '  syntax L[&T] = &T;
   '  data L[&T] = l(&T x);
   '  data[L[int]] v = l(1);
   ");

test bool AmbiguousSourcesForUndeclaredTargetRoleOfParameterizedType() = unexpectedTypeInModule(
   "module AmbiguousSourcesForUndeclaredTargetRoleOfParameterizedType
   '  syntax E = \"e\";
   '  syntax L[&T] = &T;
   '  data L[&T] = l(&T x);
   '  lexical[L[E]] f(lexical[L[E]] x) = x; // both syntax L and data L could be modified to lexical L
   ");

test bool UndeclaredParameterizedNameInModifier() = undeclaredTypeInModule(
   "module UndeclaredParameterizedNameInModifier
   '  data[Bag[int]] f(data[Bag[int]] x) = x;
   ");

// ---- all combinations of two syntax roles (tests already covered above are left out)

private map[str,str] roleDeclaration = (
   "data"    : "data E = e();",
   "syntax"  : "syntax E = \"e\";",
   "lexical" : "lexical E = \"e\";",
   "keyword" : "keyword E = \"e\";",
   "layout"  : "layout E = \" \";"
);

@synopsis{This function is used for implementing test templates for different combinations of modifier roles.}
@description{
Declares the type `E` with different roles in different modules.

Different syntax roles of the same name can not be declared in the same module, so then each of them
is declared in its own extra module, which `name` imports. Syntax definitions must precede the `data` declaration.

Actual test templates can import the generated modules and use the ambiguous definitions of `E` for different
types of tests.
}
private str declareE(str name, set[str] roles) {
   list[str] syntaxRolesOfE = [r | r <- ["syntax", "lexical", "keyword", "layout"], r in roles];

   if (size(syntaxRolesOfE) > 1) {
      for (r <- syntaxRolesOfE) {
         writeModule("module <name><r>
                     '<roleDeclaration[r]>
                     '");
      }
      return intercalate("\n", ["import <name><r>;" | r <- syntaxRolesOfE] + [roleDeclaration["data"] | "data" in roles]);
   }

   return intercalate("\n", [roleDeclaration[r] | r <- syntaxRolesOfE + ["data"], r in roles]);
}

@synopsis{Test template for modifying a declaration to an undeclared role with the same name}
private bool modifyRole(str name, str declared, str target) = checkModuleOK(
   "module <name>
   '<declareE(name, {declared})>
   '<target>[E] f(<target>[E] x) = x;
   ");

@synopsis{Test template that checks that if a declaration exists for the modified type, this one is selected even though there are other declarations for the same name}
private bool preferTargetRole(str name, str other, str target) = checkModuleOK(
   "module <name>
   '<declareE(name, {other, target})>
   '<target>[E] f(<target>[E] x) = x;
   ");

@synopsis{Test templatye that checks for incompatible roles for E}
private bool incompatibleRoles(str name, str other, str target) = unexpectedTypeInModule(
   "module <name>
   '<declareE(name, {other, target})>
   '<target>[E] f(<other>[E] x) = x;
   ");

@synopsis{Test template which checks if modified type parameters which are lubbed can be modified back to the expected return type}
private bool genericModifiers(str name, str r1, str r2) = checkModuleOK(
   "module <name>
   '<r1>[&T] id(<r1>[&T] a, <r2>[&T] _b) = a;
   ");

@synopsis{Test template that checks if a modified type parameter is lubbed, the return type must be modified or you get an error}
private bool unmodifiedGenericReturnType(str name, str r1, str r2) = unexpectedTypeInModule(
   "module <name>
   '&T id(<r1>[&T] a, <r2>[&T] _b) = a; // return type is unmodified
   ");

@synopsis{Test template that checks if the outermost modifier always wins, no matter what combination of modifiers is used.}
private bool nestedModifiers(str name, str outer, str inner) = checkModuleOK(
   "module <name>
   '<declareE(name, {"syntax"})>
   '<outer>[<inner>[E]] f(<outer>[<inner>[E]] x) = x;
   '<outer>[E] g(<outer>[<inner>[E]] x) = x;
   ");


test bool ModifyDataToLexical() = modifyRole("ModifyDataToLexical", "data", "lexical");
test bool ModifyDataToKeyword() = modifyRole("ModifyDataToKeyword", "data", "keyword");
test bool ModifyDataToLayout() = modifyRole("ModifyDataToLayout", "data", "layout");
test bool ModifySyntaxToSyntax() = modifyRole("ModifySyntaxToSyntax", "syntax", "syntax");
test bool ModifySyntaxToKeyword() = modifyRole("ModifySyntaxToKeyword", "syntax", "keyword");
test bool ModifySyntaxToLayout() = modifyRole("ModifySyntaxToLayout", "syntax", "layout");
test bool ModifyLexicalToData() = modifyRole("ModifyLexicalToData", "lexical", "data");
test bool ModifyLexicalToSyntax() = modifyRole("ModifyLexicalToSyntax", "lexical", "syntax");
test bool ModifyLexicalToLexical() = modifyRole("ModifyLexicalToLexical", "lexical", "lexical");
test bool ModifyLexicalToKeyword() = modifyRole("ModifyLexicalToKeyword", "lexical", "keyword");
test bool ModifyLexicalToLayout() = modifyRole("ModifyLexicalToLayout", "lexical", "layout");
test bool ModifyKeywordToData() = modifyRole("ModifyKeywordToData", "keyword", "data");
test bool ModifyKeywordToSyntax() = modifyRole("ModifyKeywordToSyntax", "keyword", "syntax");
test bool ModifyKeywordToLexical() = modifyRole("ModifyKeywordToLexical", "keyword", "lexical");
test bool ModifyKeywordToKeyword() = modifyRole("ModifyKeywordToKeyword", "keyword", "keyword");
test bool ModifyKeywordToLayout() = modifyRole("ModifyKeywordToLayout", "keyword", "layout");
test bool ModifyLayoutToData() = modifyRole("ModifyLayoutToData", "layout", "data");
test bool ModifyLayoutToSyntax() = modifyRole("ModifyLayoutToSyntax", "layout", "syntax");
test bool ModifyLayoutToLexical() = modifyRole("ModifyLayoutToLexical", "layout", "lexical");
test bool ModifyLayoutToKeyword() = modifyRole("ModifyLayoutToKeyword", "layout", "keyword");
test bool ModifyLayoutToLayout() = modifyRole("ModifyLayoutToLayout", "layout", "layout");

test bool PreferLexicalOverData() = preferTargetRole("PreferLexicalOverData", "data", "lexical");
test bool PreferKeywordOverData() = preferTargetRole("PreferKeywordOverData", "data", "keyword");
test bool PreferLayoutOverData() = preferTargetRole("PreferLayoutOverData", "data", "layout");
test bool PreferDataOverLexical() = preferTargetRole("PreferDataOverLexical", "lexical", "data");
test bool PreferDataOverKeyword() = preferTargetRole("PreferDataOverKeyword", "keyword", "data");
test bool PreferDataOverLayout() = preferTargetRole("PreferDataOverLayout", "layout", "data");
// different syntax roles of the same name, declared in two imported modules
test bool PreferLexicalOverSyntax() = preferTargetRole("PreferLexicalOverSyntax", "syntax", "lexical");
test bool PreferKeywordOverSyntax() = preferTargetRole("PreferKeywordOverSyntax", "syntax", "keyword");
test bool PreferLayoutOverSyntax() = preferTargetRole("PreferLayoutOverSyntax", "syntax", "layout");
test bool PreferSyntaxOverLexical() = preferTargetRole("PreferSyntaxOverLexical", "lexical", "syntax");
test bool PreferKeywordOverLexical() = preferTargetRole("PreferKeywordOverLexical", "lexical", "keyword");
test bool PreferLayoutOverLexical() = preferTargetRole("PreferLayoutOverLexical", "lexical", "layout");
test bool PreferSyntaxOverKeyword() = preferTargetRole("PreferSyntaxOverKeyword", "keyword", "syntax");
test bool PreferLexicalOverKeyword() = preferTargetRole("PreferLexicalOverKeyword", "keyword", "lexical");
test bool PreferLayoutOverKeyword() = preferTargetRole("PreferLayoutOverKeyword", "keyword", "layout");
test bool PreferSyntaxOverLayout() = preferTargetRole("PreferSyntaxOverLayout", "layout", "syntax");
test bool PreferLexicalOverLayout() = preferTargetRole("PreferLexicalOverLayout", "layout", "lexical");
test bool PreferKeywordOverLayout() = preferTargetRole("PreferKeywordOverLayout", "layout", "keyword");

test bool IncompatibleDataAsLexical() = incompatibleRoles("IncompatibleDataAsLexical", "data", "lexical");
test bool IncompatibleDataAsKeyword() = incompatibleRoles("IncompatibleDataAsKeyword", "data", "keyword");
test bool IncompatibleDataAsLayout() = incompatibleRoles("IncompatibleDataAsLayout", "data", "layout");
test bool IncompatibleLexicalAsData() = incompatibleRoles("IncompatibleLexicalAsData", "lexical", "data");
test bool IncompatibleKeywordAsData() = incompatibleRoles("IncompatibleKeywordAsData", "keyword", "data");
test bool IncompatibleLayoutAsData() = incompatibleRoles("IncompatibleLayoutAsData", "layout", "data");
// different syntax roles of the same name, declared in two imported modules
test bool IncompatibleSyntaxAsLexical() = incompatibleRoles("IncompatibleSyntaxAsLexical", "syntax", "lexical");
test bool IncompatibleSyntaxAsKeyword() = incompatibleRoles("IncompatibleSyntaxAsKeyword", "syntax", "keyword");
test bool IncompatibleSyntaxAsLayout() = incompatibleRoles("IncompatibleSyntaxAsLayout", "syntax", "layout");
test bool IncompatibleLexicalAsSyntax() = incompatibleRoles("IncompatibleLexicalAsSyntax", "lexical", "syntax");
test bool IncompatibleLexicalAsKeyword() = incompatibleRoles("IncompatibleLexicalAsKeyword", "lexical", "keyword");
test bool IncompatibleLexicalAsLayout() = incompatibleRoles("IncompatibleLexicalAsLayout", "lexical", "layout");
test bool IncompatibleKeywordAsSyntax() = incompatibleRoles("IncompatibleKeywordAsSyntax", "keyword", "syntax");
test bool IncompatibleKeywordAsLexical() = incompatibleRoles("IncompatibleKeywordAsLexical", "keyword", "lexical");
test bool IncompatibleKeywordAsLayout() = incompatibleRoles("IncompatibleKeywordAsLayout", "keyword", "layout");
test bool IncompatibleLayoutAsSyntax() = incompatibleRoles("IncompatibleLayoutAsSyntax", "layout", "syntax");
test bool IncompatibleLayoutAsLexical() = incompatibleRoles("IncompatibleLayoutAsLexical", "layout", "lexical");
test bool IncompatibleLayoutAsKeyword() = incompatibleRoles("IncompatibleLayoutAsKeyword", "layout", "keyword");

test bool GenericModifiersDataData() = genericModifiers("GenericModifiersDataData", "data", "data");
test bool GenericModifiersDataLexical() = genericModifiers("GenericModifiersDataLexical", "data", "lexical");
test bool GenericModifiersDataKeyword() = genericModifiers("GenericModifiersDataKeyword", "data", "keyword");
test bool GenericModifiersDataLayout() = genericModifiers("GenericModifiersDataLayout", "data", "layout");
test bool GenericModifiersSyntaxData() = genericModifiers("GenericModifiersSyntaxData", "syntax", "data");
test bool GenericModifiersSyntaxSyntax() = genericModifiers("GenericModifiersSyntaxSyntax", "syntax", "syntax");
test bool GenericModifiersSyntaxLexical() = genericModifiers("GenericModifiersSyntaxLexical", "syntax", "lexical");
test bool GenericModifiersSyntaxKeyword() = genericModifiers("GenericModifiersSyntaxKeyword", "syntax", "keyword");
test bool GenericModifiersSyntaxLayout() = genericModifiers("GenericModifiersSyntaxLayout", "syntax", "layout");
test bool GenericModifiersLexicalData() = genericModifiers("GenericModifiersLexicalData", "lexical", "data");
test bool GenericModifiersLexicalSyntax() = genericModifiers("GenericModifiersLexicalSyntax", "lexical", "syntax");
test bool GenericModifiersLexicalLexical() = genericModifiers("GenericModifiersLexicalLexical", "lexical", "lexical");
test bool GenericModifiersLexicalKeyword() = genericModifiers("GenericModifiersLexicalKeyword", "lexical", "keyword");
test bool GenericModifiersLexicalLayout() = genericModifiers("GenericModifiersLexicalLayout", "lexical", "layout");
test bool GenericModifiersKeywordData() = genericModifiers("GenericModifiersKeywordData", "keyword", "data");
test bool GenericModifiersKeywordSyntax() = genericModifiers("GenericModifiersKeywordSyntax", "keyword", "syntax");
test bool GenericModifiersKeywordLexical() = genericModifiers("GenericModifiersKeywordLexical", "keyword", "lexical");
test bool GenericModifiersKeywordKeyword() = genericModifiers("GenericModifiersKeywordKeyword", "keyword", "keyword");
test bool GenericModifiersKeywordLayout() = genericModifiers("GenericModifiersKeywordLayout", "keyword", "layout");
test bool GenericModifiersLayoutData() = genericModifiers("GenericModifiersLayoutData", "layout", "data");
test bool GenericModifiersLayoutSyntax() = genericModifiers("GenericModifiersLayoutSyntax", "layout", "syntax");
test bool GenericModifiersLayoutLexical() = genericModifiers("GenericModifiersLayoutLexical", "layout", "lexical");
test bool GenericModifiersLayoutKeyword() = genericModifiers("GenericModifiersLayoutKeyword", "layout", "keyword");
test bool GenericModifiersLayoutLayout() = genericModifiers("GenericModifiersLayoutLayout", "layout", "layout");

test bool UnmodifiedGenericReturnDataData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataData", "data", "data");
test bool UnmodifiedGenericReturnDataLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataLexical", "data", "lexical");
test bool UnmodifiedGenericReturnDataKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataKeyword", "data", "keyword");
test bool UnmodifiedGenericReturnDataLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataLayout", "data", "layout");
test bool UnmodifiedGenericReturnSyntaxData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxData", "syntax", "data");
test bool UnmodifiedGenericReturnSyntaxSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxSyntax", "syntax", "syntax");
test bool UnmodifiedGenericReturnSyntaxLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxLexical", "syntax", "lexical");
test bool UnmodifiedGenericReturnSyntaxKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxKeyword", "syntax", "keyword");
test bool UnmodifiedGenericReturnSyntaxLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxLayout", "syntax", "layout");
test bool UnmodifiedGenericReturnLexicalData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalData", "lexical", "data");
test bool UnmodifiedGenericReturnLexicalSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalSyntax", "lexical", "syntax");
test bool UnmodifiedGenericReturnLexicalLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalLexical", "lexical", "lexical");
test bool UnmodifiedGenericReturnLexicalKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalKeyword", "lexical", "keyword");
test bool UnmodifiedGenericReturnLexicalLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalLayout", "lexical", "layout");
test bool UnmodifiedGenericReturnKeywordData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordData", "keyword", "data");
test bool UnmodifiedGenericReturnKeywordSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordSyntax", "keyword", "syntax");
test bool UnmodifiedGenericReturnKeywordLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordLexical", "keyword", "lexical");
test bool UnmodifiedGenericReturnKeywordKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordKeyword", "keyword", "keyword");
test bool UnmodifiedGenericReturnKeywordLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordLayout", "keyword", "layout");
test bool UnmodifiedGenericReturnLayoutData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutData", "layout", "data");
test bool UnmodifiedGenericReturnLayoutSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutSyntax", "layout", "syntax");
test bool UnmodifiedGenericReturnLayoutLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutLexical", "layout", "lexical");
test bool UnmodifiedGenericReturnLayoutKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutKeyword", "layout", "keyword");
test bool UnmodifiedGenericReturnLayoutLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutLayout", "layout", "layout");

test bool NestedModifiersDataData() = nestedModifiers("NestedModifiersDataData", "data", "data");
test bool NestedModifiersDataSyntax() = nestedModifiers("NestedModifiersDataSyntax", "data", "syntax");
test bool NestedModifiersDataLexical() = nestedModifiers("NestedModifiersDataLexical", "data", "lexical");
test bool NestedModifiersDataKeyword() = nestedModifiers("NestedModifiersDataKeyword", "data", "keyword");
test bool NestedModifiersDataLayout() = nestedModifiers("NestedModifiersDataLayout", "data", "layout");
test bool NestedModifiersSyntaxData() = nestedModifiers("NestedModifiersSyntaxData", "syntax", "data");
test bool NestedModifiersSyntaxSyntax() = nestedModifiers("NestedModifiersSyntaxSyntax", "syntax", "syntax");
test bool NestedModifiersSyntaxLexical() = nestedModifiers("NestedModifiersSyntaxLexical", "syntax", "lexical");
test bool NestedModifiersSyntaxKeyword() = nestedModifiers("NestedModifiersSyntaxKeyword", "syntax", "keyword");
test bool NestedModifiersSyntaxLayout() = nestedModifiers("NestedModifiersSyntaxLayout", "syntax", "layout");
test bool NestedModifiersLexicalData() = nestedModifiers("NestedModifiersLexicalData", "lexical", "data");
test bool NestedModifiersLexicalSyntax() = nestedModifiers("NestedModifiersLexicalSyntax", "lexical", "syntax");
test bool NestedModifiersLexicalLexical() = nestedModifiers("NestedModifiersLexicalLexical", "lexical", "lexical");
test bool NestedModifiersLexicalKeyword() = nestedModifiers("NestedModifiersLexicalKeyword", "lexical", "keyword");
test bool NestedModifiersLexicalLayout() = nestedModifiers("NestedModifiersLexicalLayout", "lexical", "layout");
test bool NestedModifiersKeywordData() = nestedModifiers("NestedModifiersKeywordData", "keyword", "data");
test bool NestedModifiersKeywordSyntax() = nestedModifiers("NestedModifiersKeywordSyntax", "keyword", "syntax");
test bool NestedModifiersKeywordLexical() = nestedModifiers("NestedModifiersKeywordLexical", "keyword", "lexical");
test bool NestedModifiersKeywordKeyword() = nestedModifiers("NestedModifiersKeywordKeyword", "keyword", "keyword");
test bool NestedModifiersKeywordLayout() = nestedModifiers("NestedModifiersKeywordLayout", "keyword", "layout");
test bool NestedModifiersLayoutData() = nestedModifiers("NestedModifiersLayoutData", "layout", "data");
test bool NestedModifiersLayoutSyntax() = nestedModifiers("NestedModifiersLayoutSyntax", "layout", "syntax");
test bool NestedModifiersLayoutLexical() = nestedModifiers("NestedModifiersLayoutLexical", "layout", "lexical");
test bool NestedModifiersLayoutKeyword() = nestedModifiers("NestedModifiersLayoutKeyword", "layout", "keyword");
test bool NestedModifiersLayoutLayout() = nestedModifiers("NestedModifiersLayoutLayout", "layout", "layout");
