====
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
====

README for the Rascal Compiler

The Rascal compiler translates type-checked Rascal modules to Java source code. The generated code
has to be compiled by a Java compiler and uses the runtime classes in src/org/rascalmpl/runtime.

All paths below are relative to this directory, unless they start with src/ (the root of the project).


Compilation pipeline

1. Type check           ../check/Checker.rsc
                        Uses TypePal. The result is a TModel that contains, amongst others,
                        all types, scopes, definitions and uses in the module.
2. Rascal -> muRascal   function r2mu in Rascal2muRascal/RascalModule.rsc
                        muRascal is a small intermediate language.
3. Simplification       muRascal/AST.rsc
                        Rewrite rules on the muRascal constructors. They are applied while terms are being
                        constructed, so a term may differ from the way it was written in the translator.
4. muRascal -> Java     function muRascal2Java in muRascal2Java/CodeGen.rsc

Compile.rsc connects these steps: it passes the function compile1 (steps 2-4 for one module) to the type
checker, which calls it for each module. Checking and code generation are therefore interleaved, and imported
modules are compiled as well when needed.


Generated files

For a module a::b::C the following files are generated, all in a subdirectory rascal/a/b:

File                Contents                                            Location in PathConfig
$C.java             class for the module, extends $RascalModule         generatedSources
$C_$I.java          interface of that class                             generatedSources
$CTests.java        JUnit tests, only when the module contains tests    generatedTestSources
$C.constants        constants (binary), only when there are any         generatedResources
$C.tpl              TModel (binary), written by the type checker        generatedResources (default: bin)

The generated* fields are added to PathConfig in ../CompilerPathConfig.rsc.

Never edit generated Java code: change the compiler, the runtime, or the Rascal source and regenerate.


Main functions (in Compile.rsc)

list[Message] compile(str qualifiedModuleName, RascalCompilerConfig compilerConfig)
list[Message] compile(list[str] qualifiedModuleNames, RascalCompilerConfig compilerConfig)
list[Message] compile(loc moduleLoc, RascalCompilerConfig compilerConfig)

int main(PathConfig pcfg = ..., list[loc] modules = [], ...)

Note: compile(list[loc] moduleLocs, ...) is not yet implemented and only returns an info message. Since main
uses that function, main does not generate code either.

A RascalCompilerConfig is created by rascalCompilerConfig(pcfg, ...) in ../check/RascalConfig.rsc. Useful options:

verbose             print the name and compilation time of each compiled module
logWrittenFiles     print the location of all files that are written
logPathConfig       print the PathConfig that is used
optimizeVisit       optimize visit statements (default: true)
enableAsserts       enable assert statements (default: true)
license             location of a license text to be included in the generated code

Predefined configurations can be found in ../check/TestConfigs.rsc.


Example (in the RascalShell)

import lang::rascalcore::compile::Compile;
import lang::rascalcore::check::RascalConfig;
import lang::rascalcore::CompilerPathConfig;

rascal = |file:///path/to/rascal|;
out = |file:///path/to/output|;

pcfg = pathConfig(
    srcs = [rascal + "src/org/rascalmpl/library", rascal + "src/org/rascalmpl/compiler"],
    bin = out + "classes",
    generatedSources = out + "src/main/java",
    generatedTestSources = out + "src/test/java",
    generatedResources = out + "src/main/resources",
    generatedTestResources = out + "src/test/resources");

compile("lang::rascalcore::compile::Examples::Fac", rascalCompilerConfig(pcfg));


Command line

The class org.rascalmpl.shell.RascalCompile, which is also used by "mvn compile", only runs the type checker
(lang::rascalcore::check::Checker). It writes .tpl files, but does not generate Java code.

Drivers that do generate Java code are in src/org/rascalmpl/compiler:

RascalGenerateSources.rsc   Entry point for code generation, calls CompileParserGenerator
CompileParserGenerator.rsc  Compile the parser generator and the library modules it needs
GenerateTestSources.rsc     Compile the Rascal tests, or the complete library with argument "all"
CompileTestSources.rsc      Compile selected library modules and the Rascal tests

The last two contain hard-coded paths that have to be adapted to your own setup.


Ignoring modules and functions

Modules and functions with a tag @ignore or @ignoreCompiler are not compiled. For test functions an ignored
JUnit test is generated.


Directory structure

AREADME.txt             This file
AToDoList.txt           Old todo list for the compiler project
Compile.rsc             Compile Rascal modules
CompileTimeError.rsc    Exceptions used by the compiler

Rascal2muRascal         Translator Rascal -> muRascal
  RascalModule            Modules (r2mu)
  RascalDeclaration       Declarations of variables and functions
  RascalStatement         Statements
  RascalExpression        Expressions
  RascalPattern           Match operator and all patterns, including backtracking
  RascalType              Types
  RascalConstantCall      Compile-time evaluation of selected calls with constant arguments
  ConcreteSyntax          Parsing of concrete syntax fragments
  ModuleInfo              Global state while translating a module
  TmpAndLabel             Management of temporaries and labels
  TypeUtils               Access to the information in the TModel
  Common                  Shared auxiliary functions

muRascal                The muRascal language
  AST                     Abstract syntax and simplification rules
  Primitives              Constant folding of primitives (currently completely commented out)

muRascal2Java           Translator muRascal -> Java
  CodeGen                 Main code generator
  Interface               Generate the interface of a module
  Tests                   Generate the JUnit test class of a module
  Resolvers               Generate resolvers for overloaded functions
  JGenie                  State and services during the code generation for one module
  Conversions             Conversion of types and values to Java
  Primitives              Code for Rascal primitives
  Writers                 Code for list, set, map and string writers

util
  Names                   Names of generated classes, packages and directories

Examples                Example modules used while developing the compiler


Related directories

../check                Type checker
../package              Packager for compiled modules (Packager.rsc)
src/org/rascalmpl/runtime
                        Runtime classes used by the generated code, most notably $RascalModule.java

Adding a new muRascal construct typically requires a constructor in muRascal/AST.rsc, a case for the function
trans in muRascal2Java/CodeGen.rsc and, possibly, an auxiliary function in $RascalModule.java.
