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
import Node;
import lang::rascalcore::check::ATypeBase;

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

test bool DataModifierDoesNotPreserveSyntaxRole() = checkModuleAndFilter(
   "module DataModifierDoesNotPreserveSyntaxRole
   '  syntax A = \"a\";
   '  data A = a();
   '  // even though this is a type-preserving function,
   '  // it will up-cast &T to Tree if called with a non-terminal
   '  data[&T] castIt(data[&T] i) = i;
   '  // here &T should be bound to adt(\"Tree\",[]) and not to sort(\"A\"), statically.
   '  syntax[A] shouldNotAssignStatically = castIt([syntax[A]] \"a\");
   ", ["Types data[&T] and A do not match"]);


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

private map[SyntaxRole, str] roleDeclaration = (
   dataSyntax()        : "data E = e();",
   contextFreeSyntax() : "syntax E = \"e\";",
   lexicalSyntax()     : "lexical E = \"e\";",
   keywordSyntax()     : "keyword E = \"e\";",
   layoutSyntax()      : "layout E = \" \";"
);

@synopsis{Short for `prettySyntaxRole`: the type `name` modified to syntax role `r`, as in `lexical[E]`}
private str role(str name, SyntaxRole r) = prettySyntaxRole(name, r);

@synopsis{This function is used for implementing test templates for different combinations of modifier roles.}
@description{
Declares the type `E` with different roles in different modules.

Different syntax roles of the same name can not be declared in the same module, so then each of them
is declared in its own extra module, which `name` imports. Syntax definitions must precede the `data` declaration.

Actual test templates can import the generated modules and use the ambiguous definitions of `E` for different
types of tests.
}
private str declareE(str name, set[SyntaxRole] roles) {
   list[SyntaxRole] syntaxRolesOfE = [r | r <- [contextFreeSyntax(), lexicalSyntax(), keywordSyntax(), layoutSyntax()], r in roles];

   if (size(syntaxRolesOfE) > 1) {
      for (r <- syntaxRolesOfE) {
         writeModule("module <name><getName(r)>
                     '<roleDeclaration[r]>
                     '");
      }
      return intercalate("\n", ["import <name><getName(r)>;" | r <- syntaxRolesOfE] + [roleDeclaration[dataSyntax()] | dataSyntax() in roles]);
   }

   return intercalate("\n", [roleDeclaration[r] | r <- syntaxRolesOfE + [dataSyntax()], r in roles]);
}

@synopsis{Test template for modifying a declaration to an undeclared role with the same name}
private bool modifyRole(str name, SyntaxRole declared, SyntaxRole target) = checkModuleOK(
   "module <name>
   '<declareE(name, {declared})>
   '<role("E", target)> f(<role("E", target)> x) = x;
   ");

@synopsis{Test template that checks that if a declaration exists for the modified type, this one is selected even though there are other declarations for the same name}
private bool preferTargetRole(str name, SyntaxRole other, SyntaxRole target) = checkModuleOK(
   "module <name>
   '<declareE(name, {other, target})>
   '<role("E", target)> f(<role("E", target)> x) = x;
   ");

@synopsis{Test templatye that checks for incompatible roles for E}
private bool incompatibleRoles(str name, SyntaxRole other, SyntaxRole target) = unexpectedTypeInModule(
   "module <name>
   '<declareE(name, {other, target})>
   '<role("E", target)> f(<role("E", other)> x) = x;
   ");

@synopsis{Test template which checks if modified type parameters which are lubbed can be modified back to the expected return type}
private bool genericModifiers(str name, SyntaxRole r1, SyntaxRole r2) = checkModuleOK(
   "module <name>
   '<role("&T", r1)> id(<role("&T", r1)> a, <role("&T", r2)> _b) = a;
   ");

@synopsis{Test template that checks if a modified type parameter is lubbed, the return type must be modified or you get an error}
private bool unmodifiedGenericReturnType(str name, SyntaxRole r1, SyntaxRole r2) = unexpectedTypeInModule(
   "module <name>
   '&T id(<role("&T", r1)> a, <role("&T", r2)> _b) = a; // return type is unmodified
   ");

@synopsis{Test template that checks if the outermost modifier always wins, no matter what combination of modifiers is used.}
private bool nestedModifiers(str name, SyntaxRole outer, SyntaxRole inner) = checkModuleOK(
   "module <name>
   '<declareE(name, {contextFreeSyntax()})>
   '<role(role("E", inner), outer)> f(<role(role("E", inner), outer)> x) = x;
   '<role("E", outer)> g(<role(role("E", inner), outer)> x) = x;
   ");


test bool ModifyDataToLexical() = modifyRole("ModifyDataToLexical", dataSyntax(), lexicalSyntax());
test bool ModifyDataToKeyword() = modifyRole("ModifyDataToKeyword", dataSyntax(), keywordSyntax());
test bool ModifyDataToLayout() = modifyRole("ModifyDataToLayout", dataSyntax(), layoutSyntax());
test bool ModifySyntaxToSyntax() = modifyRole("ModifySyntaxToSyntax", contextFreeSyntax(), contextFreeSyntax());
test bool ModifySyntaxToKeyword() = modifyRole("ModifySyntaxToKeyword", contextFreeSyntax(), keywordSyntax());
test bool ModifySyntaxToLayout() = modifyRole("ModifySyntaxToLayout", contextFreeSyntax(), layoutSyntax());
test bool ModifyLexicalToData() = modifyRole("ModifyLexicalToData", lexicalSyntax(), dataSyntax());
test bool ModifyLexicalToSyntax() = modifyRole("ModifyLexicalToSyntax", lexicalSyntax(), contextFreeSyntax());
test bool ModifyLexicalToLexical() = modifyRole("ModifyLexicalToLexical", lexicalSyntax(), lexicalSyntax());
test bool ModifyLexicalToKeyword() = modifyRole("ModifyLexicalToKeyword", lexicalSyntax(), keywordSyntax());
test bool ModifyLexicalToLayout() = modifyRole("ModifyLexicalToLayout", lexicalSyntax(), layoutSyntax());
test bool ModifyKeywordToData() = modifyRole("ModifyKeywordToData", keywordSyntax(), dataSyntax());
test bool ModifyKeywordToSyntax() = modifyRole("ModifyKeywordToSyntax", keywordSyntax(), contextFreeSyntax());
test bool ModifyKeywordToLexical() = modifyRole("ModifyKeywordToLexical", keywordSyntax(), lexicalSyntax());
test bool ModifyKeywordToKeyword() = modifyRole("ModifyKeywordToKeyword", keywordSyntax(), keywordSyntax());
test bool ModifyKeywordToLayout() = modifyRole("ModifyKeywordToLayout", keywordSyntax(), layoutSyntax());
test bool ModifyLayoutToData() = modifyRole("ModifyLayoutToData", layoutSyntax(), dataSyntax());
test bool ModifyLayoutToSyntax() = modifyRole("ModifyLayoutToSyntax", layoutSyntax(), contextFreeSyntax());
test bool ModifyLayoutToLexical() = modifyRole("ModifyLayoutToLexical", layoutSyntax(), lexicalSyntax());
test bool ModifyLayoutToKeyword() = modifyRole("ModifyLayoutToKeyword", layoutSyntax(), keywordSyntax());
test bool ModifyLayoutToLayout() = modifyRole("ModifyLayoutToLayout", layoutSyntax(), layoutSyntax());

test bool PreferLexicalOverData() = preferTargetRole("PreferLexicalOverData", dataSyntax(), lexicalSyntax());
test bool PreferKeywordOverData() = preferTargetRole("PreferKeywordOverData", dataSyntax(), keywordSyntax());
test bool PreferLayoutOverData() = preferTargetRole("PreferLayoutOverData", dataSyntax(), layoutSyntax());
test bool PreferDataOverLexical() = preferTargetRole("PreferDataOverLexical", lexicalSyntax(), dataSyntax());
test bool PreferDataOverKeyword() = preferTargetRole("PreferDataOverKeyword", keywordSyntax(), dataSyntax());
test bool PreferDataOverLayout() = preferTargetRole("PreferDataOverLayout", layoutSyntax(), dataSyntax());
// different syntax roles of the same name, declared in two imported modules
test bool PreferLexicalOverSyntax() = preferTargetRole("PreferLexicalOverSyntax", contextFreeSyntax(), lexicalSyntax());
test bool PreferKeywordOverSyntax() = preferTargetRole("PreferKeywordOverSyntax", contextFreeSyntax(), keywordSyntax());
test bool PreferLayoutOverSyntax() = preferTargetRole("PreferLayoutOverSyntax", contextFreeSyntax(), layoutSyntax());
test bool PreferSyntaxOverLexical() = preferTargetRole("PreferSyntaxOverLexical", lexicalSyntax(), contextFreeSyntax());
test bool PreferKeywordOverLexical() = preferTargetRole("PreferKeywordOverLexical", lexicalSyntax(), keywordSyntax());
test bool PreferLayoutOverLexical() = preferTargetRole("PreferLayoutOverLexical", lexicalSyntax(), layoutSyntax());
test bool PreferSyntaxOverKeyword() = preferTargetRole("PreferSyntaxOverKeyword", keywordSyntax(), contextFreeSyntax());
test bool PreferLexicalOverKeyword() = preferTargetRole("PreferLexicalOverKeyword", keywordSyntax(), lexicalSyntax());
test bool PreferLayoutOverKeyword() = preferTargetRole("PreferLayoutOverKeyword", keywordSyntax(), layoutSyntax());
test bool PreferSyntaxOverLayout() = preferTargetRole("PreferSyntaxOverLayout", layoutSyntax(), contextFreeSyntax());
test bool PreferLexicalOverLayout() = preferTargetRole("PreferLexicalOverLayout", layoutSyntax(), lexicalSyntax());
test bool PreferKeywordOverLayout() = preferTargetRole("PreferKeywordOverLayout", layoutSyntax(), keywordSyntax());

test bool IncompatibleDataAsLexical() = incompatibleRoles("IncompatibleDataAsLexical", dataSyntax(), lexicalSyntax());
test bool IncompatibleDataAsKeyword() = incompatibleRoles("IncompatibleDataAsKeyword", dataSyntax(), keywordSyntax());
test bool IncompatibleDataAsLayout() = incompatibleRoles("IncompatibleDataAsLayout", dataSyntax(), layoutSyntax());
test bool IncompatibleLexicalAsData() = incompatibleRoles("IncompatibleLexicalAsData", lexicalSyntax(), dataSyntax());
test bool IncompatibleKeywordAsData() = incompatibleRoles("IncompatibleKeywordAsData", keywordSyntax(), dataSyntax());
test bool IncompatibleLayoutAsData() = incompatibleRoles("IncompatibleLayoutAsData", layoutSyntax(), dataSyntax());
// different syntax roles of the same name, declared in two imported modules
test bool IncompatibleSyntaxAsLexical() = incompatibleRoles("IncompatibleSyntaxAsLexical", contextFreeSyntax(), lexicalSyntax());
test bool IncompatibleSyntaxAsKeyword() = incompatibleRoles("IncompatibleSyntaxAsKeyword", contextFreeSyntax(), keywordSyntax());
test bool IncompatibleSyntaxAsLayout() = incompatibleRoles("IncompatibleSyntaxAsLayout", contextFreeSyntax(), layoutSyntax());
test bool IncompatibleLexicalAsSyntax() = incompatibleRoles("IncompatibleLexicalAsSyntax", lexicalSyntax(), contextFreeSyntax());
test bool IncompatibleLexicalAsKeyword() = incompatibleRoles("IncompatibleLexicalAsKeyword", lexicalSyntax(), keywordSyntax());
test bool IncompatibleLexicalAsLayout() = incompatibleRoles("IncompatibleLexicalAsLayout", lexicalSyntax(), layoutSyntax());
test bool IncompatibleKeywordAsSyntax() = incompatibleRoles("IncompatibleKeywordAsSyntax", keywordSyntax(), contextFreeSyntax());
test bool IncompatibleKeywordAsLexical() = incompatibleRoles("IncompatibleKeywordAsLexical", keywordSyntax(), lexicalSyntax());
test bool IncompatibleKeywordAsLayout() = incompatibleRoles("IncompatibleKeywordAsLayout", keywordSyntax(), layoutSyntax());
test bool IncompatibleLayoutAsSyntax() = incompatibleRoles("IncompatibleLayoutAsSyntax", layoutSyntax(), contextFreeSyntax());
test bool IncompatibleLayoutAsLexical() = incompatibleRoles("IncompatibleLayoutAsLexical", layoutSyntax(), lexicalSyntax());
test bool IncompatibleLayoutAsKeyword() = incompatibleRoles("IncompatibleLayoutAsKeyword", layoutSyntax(), keywordSyntax());

test bool GenericModifiersDataData() = genericModifiers("GenericModifiersDataData", dataSyntax(), dataSyntax());
test bool GenericModifiersDataLexical() = genericModifiers("GenericModifiersDataLexical", dataSyntax(), lexicalSyntax());
test bool GenericModifiersDataKeyword() = genericModifiers("GenericModifiersDataKeyword", dataSyntax(), keywordSyntax());
test bool GenericModifiersDataLayout() = genericModifiers("GenericModifiersDataLayout", dataSyntax(), layoutSyntax());
test bool GenericModifiersSyntaxData() = genericModifiers("GenericModifiersSyntaxData", contextFreeSyntax(), dataSyntax());
test bool GenericModifiersSyntaxSyntax() = genericModifiers("GenericModifiersSyntaxSyntax", contextFreeSyntax(), contextFreeSyntax());
test bool GenericModifiersSyntaxLexical() = genericModifiers("GenericModifiersSyntaxLexical", contextFreeSyntax(), lexicalSyntax());
test bool GenericModifiersSyntaxKeyword() = genericModifiers("GenericModifiersSyntaxKeyword", contextFreeSyntax(), keywordSyntax());
test bool GenericModifiersSyntaxLayout() = genericModifiers("GenericModifiersSyntaxLayout", contextFreeSyntax(), layoutSyntax());
test bool GenericModifiersLexicalData() = genericModifiers("GenericModifiersLexicalData", lexicalSyntax(), dataSyntax());
test bool GenericModifiersLexicalSyntax() = genericModifiers("GenericModifiersLexicalSyntax", lexicalSyntax(), contextFreeSyntax());
test bool GenericModifiersLexicalLexical() = genericModifiers("GenericModifiersLexicalLexical", lexicalSyntax(), lexicalSyntax());
test bool GenericModifiersLexicalKeyword() = genericModifiers("GenericModifiersLexicalKeyword", lexicalSyntax(), keywordSyntax());
test bool GenericModifiersLexicalLayout() = genericModifiers("GenericModifiersLexicalLayout", lexicalSyntax(), layoutSyntax());
test bool GenericModifiersKeywordData() = genericModifiers("GenericModifiersKeywordData", keywordSyntax(), dataSyntax());
test bool GenericModifiersKeywordSyntax() = genericModifiers("GenericModifiersKeywordSyntax", keywordSyntax(), contextFreeSyntax());
test bool GenericModifiersKeywordLexical() = genericModifiers("GenericModifiersKeywordLexical", keywordSyntax(), lexicalSyntax());
test bool GenericModifiersKeywordKeyword() = genericModifiers("GenericModifiersKeywordKeyword", keywordSyntax(), keywordSyntax());
test bool GenericModifiersKeywordLayout() = genericModifiers("GenericModifiersKeywordLayout", keywordSyntax(), layoutSyntax());
test bool GenericModifiersLayoutData() = genericModifiers("GenericModifiersLayoutData", layoutSyntax(), dataSyntax());
test bool GenericModifiersLayoutSyntax() = genericModifiers("GenericModifiersLayoutSyntax", layoutSyntax(), contextFreeSyntax());
test bool GenericModifiersLayoutLexical() = genericModifiers("GenericModifiersLayoutLexical", layoutSyntax(), lexicalSyntax());
test bool GenericModifiersLayoutKeyword() = genericModifiers("GenericModifiersLayoutKeyword", layoutSyntax(), keywordSyntax());
test bool GenericModifiersLayoutLayout() = genericModifiers("GenericModifiersLayoutLayout", layoutSyntax(), layoutSyntax());

test bool UnmodifiedGenericReturnDataData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataData", dataSyntax(), dataSyntax());
test bool UnmodifiedGenericReturnDataLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataLexical", dataSyntax(), lexicalSyntax());
test bool UnmodifiedGenericReturnDataKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataKeyword", dataSyntax(), keywordSyntax());
test bool UnmodifiedGenericReturnDataLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnDataLayout", dataSyntax(), layoutSyntax());
test bool UnmodifiedGenericReturnSyntaxData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxData", contextFreeSyntax(), dataSyntax());
test bool UnmodifiedGenericReturnSyntaxSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxSyntax", contextFreeSyntax(), contextFreeSyntax());
test bool UnmodifiedGenericReturnSyntaxLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxLexical", contextFreeSyntax(), lexicalSyntax());
test bool UnmodifiedGenericReturnSyntaxKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxKeyword", contextFreeSyntax(), keywordSyntax());
test bool UnmodifiedGenericReturnSyntaxLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnSyntaxLayout", contextFreeSyntax(), layoutSyntax());
test bool UnmodifiedGenericReturnLexicalData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalData", lexicalSyntax(), dataSyntax());
test bool UnmodifiedGenericReturnLexicalSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalSyntax", lexicalSyntax(), contextFreeSyntax());
test bool UnmodifiedGenericReturnLexicalLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalLexical", lexicalSyntax(), lexicalSyntax());
test bool UnmodifiedGenericReturnLexicalKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalKeyword", lexicalSyntax(), keywordSyntax());
test bool UnmodifiedGenericReturnLexicalLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLexicalLayout", lexicalSyntax(), layoutSyntax());
test bool UnmodifiedGenericReturnKeywordData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordData", keywordSyntax(), dataSyntax());
test bool UnmodifiedGenericReturnKeywordSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordSyntax", keywordSyntax(), contextFreeSyntax());
test bool UnmodifiedGenericReturnKeywordLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordLexical", keywordSyntax(), lexicalSyntax());
test bool UnmodifiedGenericReturnKeywordKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordKeyword", keywordSyntax(), keywordSyntax());
test bool UnmodifiedGenericReturnKeywordLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnKeywordLayout", keywordSyntax(), layoutSyntax());
test bool UnmodifiedGenericReturnLayoutData() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutData", layoutSyntax(), dataSyntax());
test bool UnmodifiedGenericReturnLayoutSyntax() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutSyntax", layoutSyntax(), contextFreeSyntax());
test bool UnmodifiedGenericReturnLayoutLexical() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutLexical", layoutSyntax(), lexicalSyntax());
test bool UnmodifiedGenericReturnLayoutKeyword() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutKeyword", layoutSyntax(), keywordSyntax());
test bool UnmodifiedGenericReturnLayoutLayout() = unmodifiedGenericReturnType("UnmodifiedGenericReturnLayoutLayout", layoutSyntax(), layoutSyntax());

test bool NestedModifiersDataData() = nestedModifiers("NestedModifiersDataData", dataSyntax(), dataSyntax());
test bool NestedModifiersDataSyntax() = nestedModifiers("NestedModifiersDataSyntax", dataSyntax(), contextFreeSyntax());
test bool NestedModifiersDataLexical() = nestedModifiers("NestedModifiersDataLexical", dataSyntax(), lexicalSyntax());
test bool NestedModifiersDataKeyword() = nestedModifiers("NestedModifiersDataKeyword", dataSyntax(), keywordSyntax());
test bool NestedModifiersDataLayout() = nestedModifiers("NestedModifiersDataLayout", dataSyntax(), layoutSyntax());
test bool NestedModifiersSyntaxData() = nestedModifiers("NestedModifiersSyntaxData", contextFreeSyntax(), dataSyntax());
test bool NestedModifiersSyntaxSyntax() = nestedModifiers("NestedModifiersSyntaxSyntax", contextFreeSyntax(), contextFreeSyntax());
test bool NestedModifiersSyntaxLexical() = nestedModifiers("NestedModifiersSyntaxLexical", contextFreeSyntax(), lexicalSyntax());
test bool NestedModifiersSyntaxKeyword() = nestedModifiers("NestedModifiersSyntaxKeyword", contextFreeSyntax(), keywordSyntax());
test bool NestedModifiersSyntaxLayout() = nestedModifiers("NestedModifiersSyntaxLayout", contextFreeSyntax(), layoutSyntax());
test bool NestedModifiersLexicalData() = nestedModifiers("NestedModifiersLexicalData", lexicalSyntax(), dataSyntax());
test bool NestedModifiersLexicalSyntax() = nestedModifiers("NestedModifiersLexicalSyntax", lexicalSyntax(), contextFreeSyntax());
test bool NestedModifiersLexicalLexical() = nestedModifiers("NestedModifiersLexicalLexical", lexicalSyntax(), lexicalSyntax());
test bool NestedModifiersLexicalKeyword() = nestedModifiers("NestedModifiersLexicalKeyword", lexicalSyntax(), keywordSyntax());
test bool NestedModifiersLexicalLayout() = nestedModifiers("NestedModifiersLexicalLayout", lexicalSyntax(), layoutSyntax());
test bool NestedModifiersKeywordData() = nestedModifiers("NestedModifiersKeywordData", keywordSyntax(), dataSyntax());
test bool NestedModifiersKeywordSyntax() = nestedModifiers("NestedModifiersKeywordSyntax", keywordSyntax(), contextFreeSyntax());
test bool NestedModifiersKeywordLexical() = nestedModifiers("NestedModifiersKeywordLexical", keywordSyntax(), lexicalSyntax());
test bool NestedModifiersKeywordKeyword() = nestedModifiers("NestedModifiersKeywordKeyword", keywordSyntax(), keywordSyntax());
test bool NestedModifiersKeywordLayout() = nestedModifiers("NestedModifiersKeywordLayout", keywordSyntax(), layoutSyntax());
test bool NestedModifiersLayoutData() = nestedModifiers("NestedModifiersLayoutData", layoutSyntax(), dataSyntax());
test bool NestedModifiersLayoutSyntax() = nestedModifiers("NestedModifiersLayoutSyntax", layoutSyntax(), contextFreeSyntax());
test bool NestedModifiersLayoutLexical() = nestedModifiers("NestedModifiersLayoutLexical", layoutSyntax(), lexicalSyntax());
test bool NestedModifiersLayoutKeyword() = nestedModifiers("NestedModifiersLayoutKeyword", layoutSyntax(), keywordSyntax());
test bool NestedModifiersLayoutLayout() = nestedModifiers("NestedModifiersLayoutLayout", layoutSyntax(), layoutSyntax());
