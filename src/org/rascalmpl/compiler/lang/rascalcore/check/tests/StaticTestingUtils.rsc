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
module lang::rascalcore::check::tests::StaticTestingUtils

/*
 * Utilities for writing tests for the Rascal Type Checker:
 * - all utilities depend on rascalTModelForLocs
 * - all utilities match for the occurence of certain phrases in the generated error messages.
 * - (in a next phase we may want to introduce a more specific error reporting datatype)
 */

import IO;
import String;
import Location;
import Message;
import Relation;
import Set;
import util::Reflective;
import ParseTree;
import util::FileSystem;
import lang::rascalcore::check::RascalConfig;

import lang::rascalcore::check::Checker;
import lang::rascalcore::check::TestConfigs;
import lang::rascal::\syntax::Rascal;

import analysis::typepal::LocationChecks;

bool verbose = false;

PathConfig pathConfigForTesting() {
  return getDefaultTestingPathConfig();
}

str abbrev(str s) { return size(s) < 220 ? s : "<s[0..217]> ..."; }

bool matches(str subject, str pat){
    pat = uncapitalize(pat);
    subject = uncapitalize(subject);
    return all(p <- split("_", pat), contains(subject, p));
}

tuple[str,str] extractModuleNameAndBody(str moduleText){
	txt = trim(moduleText);
	if(/module\s*<nm:[A-Za-z0-9:\\]*>\s*<body:.*$>/s := txt){
		return <nm, body>;
	}
	throw "Cannot extract module name from <moduleText>";
}

loc composeModule(str stmts){
    return writeModule(
        "module TestModule<md5Hash(stmts)[..5]>
        'value main(){
        '    <stmts>\n
        '    return true;
        '}");
}

void clearMemory() {
	remove(testRoot, recursive = true);
}
str cleanName(str name)
	= replaceAll(name, "\\", "");

loc writeModule(str moduleText, str altName="", str altPath=""){
	<mname, mbody> = extractModuleNameAndBody(moduleText);
	if(altName?){
		mname = altName;
	}
	mname = replaceAll(mname, "::", "/");
    mloc = testModulesRoot +  altPath + "<cleanName(mname)>.rsc";
    writeFile(mloc, moduleText);
    parseModuleWithSpaces(mloc); // parse to assert that the module is syntactically valid
    return mloc;
}

list[loc] writeModules(str modules...)
	= [ writeModule(mname) | mname <- modules ];

void removeModule(str mname){
	pcfg = getDefaultTestingPathConfig();
	name = cleanName(mname);
	remove(testModulesRoot + "<name>.rsc");
	remove(pcfg.generatedResources + "<name>.tpl");
}

void printModules(){
	println("\<\<\<\<");
	for(f <- find(|memory:///|, "rsc")){
		println("<f> <lastModified(f)>:
		        '<readFile(f)>");
	}
	for(f <- find(|memory:///|, "tpl")){
		println("<f>: <lastModified(f)>");
	}
	println("\>\>\>\>");
}

set[Message] getErrorMessages(ModuleStatus r)
    =  { m | m <- getAllMessages(r), m is error };

set[Message] getWarningMessages(ModuleStatus r)
    = { m | m <- getAllMessages(r), m is warning };

set[Message] getAllMessages(ModuleStatus r)
	= { m | mname <- r.messages, m <- r.messages[mname] };

ModuleStatus checkStatements(str stmts) {
	clearMemory();
	mloc = composeModule(stmts);
	return rascalTModelForLocs([mloc], rascalCompilerConfig(pathConfigForTesting())[infoModuleChecked=true][verbose=verbose], dummy_compile1);
}

ModuleStatus checkModule(str moduleText){
	mloc = writeModule(moduleText);
	return  rascalTModelForLocs([mloc], rascalCompilerConfig(pathConfigForTesting())[infoModuleChecked=true][verbose=verbose], dummy_compile1);
}

bool checkStatementsAndFilter(str stmts, list[str] expected, bool errorsAllowed = true) {
     msgs = getAllMessages(checkStatements(stmts));
	 if (verbose) {
     	println(msgs);
	 }
	 if(!errorsAllowed && !isEmpty(msgs) && any(error(_,_) <- msgs)) return false;
     for(eitem <- msgs, str exp <- expected){
         if(matches(eitem.msg, exp))
               return true;
     }
     throw abbrev("<msgs>");
}
bool checkModuleAndFilter(str moduleText, list[str] expected, bool matchAll = false, bool errorsAllowed = true, PathConfig pathConfig = pathConfigForTesting()) {
	mloc = writeModule(moduleText);
	return checkModuleAndFilter([mloc], expected, matchAll=matchAll, errorsAllowed=errorsAllowed, pathConfig=pathConfig);
}
bool checkModuleAndFilter(list[loc] mlocs, list[str] expected, bool matchAll = false, bool errorsAllowed = true, PathConfig pathConfig = pathConfigForTesting()) {
	ms = rascalTModelForLocs(mlocs, rascalCompilerConfig(pathConfig)[infoModuleChecked=true][verbose=verbose], dummy_compile1);
	msgs = getAllMessages(ms);
	if (verbose) {
     	println(msgs);
	 }
	 if(!errorsAllowed && !isEmpty(msgs) && any(error(_,_) <- msgs)) return false;
	 matched = {};
     for(Message eitem <- msgs, str exp <- expected){
         if(matches(eitem.msg, exp)){
		 	if(matchAll){
				matched += eitem.msg;
			} else
               return true;
		 }
     }
	 if(matchAll) {
		return all(e <- expected, e in matched);
	 }

	 if (expected != []) {
		println("Checked <mlocs>,");
     	println("Expected one of these messages:
		        '<for (e <- expected) {>* <e>
			    '<}>");
		println("But got only these messages:");
		println(write([*msgs]));
		return false;
	 }
	 else {
		println("Checked <mlocs>,");
		println("Unexpected messages:");
		println(write([*msgs]));
		return false;
	 }
}

bool checkOK(str stmts) {
    errors = getErrorMessages(checkStatements(stmts));
    if(size(errors) == 0)
        return true;
	println(write([*errors]));
    return false;
}

bool checkModuleOK(loc moduleToCheck, PathConfig pathConfig = pathConfigForTesting()) = checkModulesOK([moduleToCheck], pathConfig = pathConfig);

bool checkModulesOK(list[loc] modulesToCheck, PathConfig pathConfig = pathConfigForTesting()) {
    errors = getErrorMessages(rascalTModelForLocs(modulesToCheck, rascalCompilerConfig(pathConfig)[infoModuleChecked=true][verbose=verbose], dummy_compile1));
    if(size(errors) == 0)
       return true;

	println(write([*errors]));
    return false;
}

bool checkModuleOK(str moduleText, PathConfig pathConfig = pathConfigForTesting()){
	pathConfig.srcs += pathConfigForTesting().srcs;
	mloc = writeModule(moduleText);
	return checkModuleOK(mloc, pathConfig=pathConfig);
}

bool validateUseDefs(str moduleName, map[str, tuple[int, set[int]]] defuses, ModuleStatus ms){
	result = true;
	<found, pt, ms> = getModuleParseTree(moduleName2moduleId(moduleName), ms);
	map[str,list[loc]] names = ();
	map[loc, str] loc2name = ();
	top-down-break visit(pt){
		case Name nm: {
			names["<nm>"] ? [] += [nm.src];
			loc2name[nm.src] = "<nm>";
		}
		case QualifiedName nm: {
			names["<nm>"] ? [] += [nm.src];
			loc2name[nm.src] = "<nm>";
		}
		case Nonterminal nm: {
			names["<nm>"] ? [] += [nm.src];
			loc2name[nm.src] = "<nm>";
		}

		case NonterminalLabel nm: {
			names["<nm>"] ? [] += [nm.src];
			loc2name[nm.src] = "<nm>";
		}
	}
	// println("names:"); iprintln(names);
	<found, tm, ms> = getTModelForModule(moduleName, ms);
	foundUseDefs = tm.useDef;
	// println("foundUseDefs:");
	// for(<u, d> <- foundUseDefs){
	// 	println("<readFile(u)>:<u> ==\> <d>");
	// }
	for(u <- domain(foundUseDefs)){
		defs = foundUseDefs[u];
		if(size(defs) != 1){
			throw "Use of name <loc2name[u]> (<u>) has multiple defines <defs>";
		}
	}
	for(str v <- defuses){
		 <def, uses> = defuses[v];
		 list[loc] occ = [];
		 if(names[v]?) occ = names[v]; else throw "Name <v> not found in tree";
		 if(!occ[def]?) {
			println("Missing define <def> for name <v>");
			result = false;
		 }
		 for(int u <- uses){
			// println("u = <u>");
			if(!occ[u]?){
				println("Missing use <u> for <v>");
				result = false;
			}
			potentialDefs = foundUseDefs[occ[u]];
			if(isEmpty(potentialDefs) || !any(d <- potentialDefs, occ[def] == (tm.logical2physical[d] ? d))){
				println("Missing def for use <u> of <v>");
				result = false;
			}
		 }
	}
	return result;
}

bool useDefOK(str moduleText, map[str, tuple[int, set[int]]] defuses, PathConfig pathConfig = pathConfigForTesting()) {
	<mname, mbody> = extractModuleNameAndBody(moduleText);
	pathConfig.srcs += pathConfigForTesting().srcs;
	mloc = writeModule(moduleText);
	ms = rascalTModelForLocs([mloc], rascalCompilerConfig(pathConfig)[verbose=verbose], dummy_compile1);

    errors = getErrorMessages(ms);
    if(size(errors) != 0){
    	throw abbrev("<errors>");
	}
	return validateUseDefs(mname, defuses, ms);
}

// ---- unexpectedType --------------------------------------------------------

list[str] unexpectedTypeMsgs = [
	   
	    "Incompatible type _",
	    "Comparison not defined on _",
	    "Initialization of _ should be _",
	    "Undefined anno _",
	    "No definition found for _",
	    "Undefined _",
	    "Cannot assign value of type _ to _",
	    "_ is defined as _ and cannot be applied to argument",
	    "Missing return statement",
	    "Return type _ expected, found _",
		"Return expression does not bind _",
	    "Type of generator should be _, found _",
	    "Pattern should be comparable with _, found _",
		"Pattern element should be comparable with _, found _",
	    "Argument of _ should be _, found _",
		"Cannot call _ with _ argument(s), _",
	    "_ not defined on _ and _",
	    "_ not defined on _",
	    "Condition should be `bool`, found _",
	    "Field _ requires _, found _",
	    "Invalid type: expected a binary relation over equivalent types, found _",
	    "Type _ does not allow fields",
	    "Bound should have type _, found _",
	    "Assertion should be `bool`, found _",
		"Assertion message should be `str`, found _",
	    "Expected subscript of type _, found _",
	    "Tuple index must be between _ and _",
	    "Cannot assign righthand side of type _ to lefthand side of type _",
	    "Field subscript _ out of range",
	    "Types _ and _ do not match",
		"Types _ and _ are not comparable",
	    "Cannot instantiate formal parameter type _",
	    "Bounds _ and _ are not comparable",
		"Type parameter(s) _ in return type of function _ not bound by its formal parameters",
	    "Returned type _ is not always a subtype of expected return type _",
		"Return statement with overloaded type _ not allowed",
		"Type parameter _ should be less than _, found _",
		"Ambiguous pattern type _",
		"Splice operator not allowed inside a tuple pattern",
		"Is defined operator `?` can only be applied to _",
		"Expected _ in slice assignment, found _",
		"The slice step must be of type _, found _",
		"The last slice index must be of type _, found _",
		"A pattern of type _ cannot be replaced by _",
		"Insert found outside replacement context",
		"Insert type should be subtype of _, found _",
		"Expected _ type parameter(s) for _, found _",
		"Type has no formal type parameters, found _ parameter(s)",
		"Expected a non-terminal type, found _",
		"Expected a binary relation, found _",
		"Constructor _ is overloaded",
		"Expression _ is overloaded",
		"Base expression _ of field selection should have a unique type",
		"_ is not uniquely resolvable",
		"Type parameter _ misses an explicit syntax role like data[_] or syntax[_]",
		"_ can not be modified to a syntax type"
];

bool unexpectedTypeInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, unexpectedTypeMsgs, pathConfig=pathConfig);

bool unexpectedTypeInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], unexpectedTypeMsgs, pathConfig=pathConfig);

bool unexpectedType(str stmts)
	= checkStatementsAndFilter(stmts, unexpectedTypeMsgs);

// ---- unitialized -----------------------------------------------------------

// NOTE: type checker does not yet support analysis of uninitialized variables, therefore this check always succeeds, for now.

bool uninitializedInModule(str _) = true;
bool uninitialized(str _) = true;

//bool uninitialized(str stmts) =
	//checkStatementsAndFilter(stmts, [
	//	"Unable to bind",
	//	"Cannot initialize",
	//	"must have an actual type before assigning"
	//]);

// ---- undeclaredVariable ----------------------------------------------------

list[str] undeclaredVariableMsgs = [
	"Undefined _",
	"Unresolved type for _",
	"Undefined typeVar _",
	"Variable(s) _ and _ should be introduced on both sides of `||` operator"
];

bool undeclaredVariableInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, undeclaredVariableMsgs, pathConfig=pathConfig);

bool undeclaredVariableInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], undeclaredVariableMsgs, pathConfig=pathConfig);

bool undeclaredVariable(str stmts) =
	checkStatementsAndFilter(stmts, undeclaredVariableMsgs);

// ---- undeclaredType --------------------------------------------------------

list[str] undeclaredTypeMsgs = [
	"Undefined _"
];
bool undeclaredTypeInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, undeclaredTypeMsgs, pathConfig=pathConfig);

bool undeclaredTypeInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], undeclaredTypeMsgs, pathConfig=pathConfig);

bool undeclaredType(str stmts) =
	checkStatementsAndFilter(stmts, undeclaredTypeMsgs);

// ---- undefinedField --------------------------------------------------------

bool undefinedField(str stmts) =
	checkStatementsAndFilter(stmts, [
		"Field _ does not exist on type _"
	]);

// ---- argumentMismatch ------------------------------------------------------

list[str] argumentMismatchMsgs = [
	"Undefined keyword argument _",
	"Expected _ argument(s),",
	"Expected _ type parameter(s)",
	"Argument _ should have type _, found _",
	"Return type _ expected, found _",
	"Keyword argument _ has type _, expected _"
];

bool argumentMismatchInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, argumentMismatchMsgs, pathConfig=pathConfig);

bool argumentMismatchInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], argumentMismatchMsgs, pathConfig=pathConfig);

bool argumentMismatch(str stmts) =
	checkStatementsAndFilter(stmts, argumentMismatchMsgs);

// ---- redeclaredVariable ----------------------------------------------------

list[str] redeclaredVariableMsgs = [
	"Undefined _ due to double declaration",
	"Double declaration of _",
	"Multiple declarations of _ are applicable here"
];

bool redeclaredVariableInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, redeclaredVariableMsgs, pathConfig=pathConfig);

bool redeclaredVariableInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], redeclaredVariableMsgs, pathConfig=pathConfig);

bool redeclaredVariable(str stmts) =
	checkStatementsAndFilter(stmts, redeclaredVariableMsgs);

// ---- cannotMatch -----------------------------------------------------------

list[str] cannotMatchMsgs = [
	"Pattern of type _ cannot be used to enumerate over _",
	"Type _ is not enumerable",
	"Incompatible type in assignment to variable _, expected _, found _",
	"Pattern should be subtype of _, found _",
	"Pattern should be comparable with _, found _",
	"Pattern element should be comparable with _, found _",
	"Expected tuple pattern with _ elements, found _",
	"Pattern variable _ has been introduced before, add explicit declaration of its type"
];

bool cannotMatchInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, cannotMatchMsgs, pathConfig=pathConfig);

bool cannotMatchInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], cannotMatchMsgs, pathConfig=pathConfig);

bool cannotMatch(str stmts) =
	checkStatementsAndFilter(stmts, cannotMatchMsgs);

// ---- unexpectedDeclaration ------------------------------------------------------

list[str] unexpectedDeclarationMsgs = [
	"Initialization of _ should be subtype of _",
	"Invalid initialization of _",
	"Undefined _",
	"Double declaration of _",
	"Duplicate declaration of _",
	"Multiple declarations of _ are applicable here",
	"Constructor _ overlaps with other declaration for type _, see _",
	"Incompatible field _ in _: _ in constructor _ clashes with _ in constructor _",
	"Constructor _ is used without qualifier and overlaps with other declaration, _",
	"Unresolved type for _",
	"Constructor _ in formal parameter should be unique",
	"Type _ should have one type argument",
	"On use add a qualifier to constructor _",
	"Remove code clone for _",
	"Ambiguous pattern type _",
	"Field name _ ignored, field names must be provided for _ fields or for none",
	"Layout type _ not allowed at _ of production",
	"Consecutive layout types _ and _ not allowed",
	"Only literals allowed in keyword declaration, found _",
	"Exclude (`\\`) requires keywords as right argument, found _",
	"Nested iteration",
	"Element name _ ignored",
	"Non-well-formed _ type, labels must be distinct",
	"Self import not allowed",
	"Extend cycle not allowed",
	"Mixed import/extend cycle not allowed",
	"Module name _ is incompatible with its file location",
	"Declaration clashes with other declaration of function _ with non-`void` result type"
];

bool unexpectedDeclarationInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, unexpectedDeclarationMsgs, pathConfig=pathConfig);

bool unexpectedDeclarationInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], unexpectedDeclarationMsgs, pathConfig=pathConfig);

bool unexpectedDeclaration(str stmts) =
	checkStatementsAndFilter(stmts, unexpectedDeclarationMsgs);

// ---- missingModule ---------------------------------------------------------

list[str] missingModuleMsgs = [
	"Reference to name _ cannot be resolved",
	"Undefined module _",
	"Module _ not found_"
];
bool missingModuleInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, missingModuleMsgs, pathConfig=pathConfig);

bool missingModuleInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], missingModuleMsgs, pathConfig=pathConfig);

bool missingModule(str stmts) =
	checkStatementsAndFilter(stmts, missingModuleMsgs);

// ---- illegalUse ------------------------------------------------------------

list[str] illegalUseMsgs = [
	"Append outside a while",
	"Right-hand side of assignment does not always have a value"
];

bool illegalUseInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, illegalUseMsgs, pathConfig=pathConfig);

bool illegalUseInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], illegalUseMsgs, pathConfig=pathConfig);

bool illegalUse(str stmts) =
    checkStatementsAndFilter(stmts, illegalUseMsgs);

// ---- ignored ------------------------------------------------------------

list[str] ignoredMsgs = [
	"Ignoring _"
];

bool ignoredInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, ignoredMsgs, pathConfig=pathConfig);

bool ignoredInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], ignoredMsgs, pathConfig=pathConfig);


bool ignored(str stmts) =
    checkStatementsAndFilter(stmts, ignoredMsgs);

// ---- deprecated -----------------------------------------------------------

list[str] deprecationMsgs = [
	"Deprecated _"
];

bool deprecationInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, deprecationMsgs, pathConfig=pathConfig, errorsAllowed=false);

bool deprecationInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], deprecationMsgs, pathConfig=pathConfig, errorsAllowed=false);


bool deprecated(str stmts) =
    checkStatementsAndFilter(stmts, deprecationMsgs, errorsAllowed=false);

// ---- nonVoidType ----------------------------------------------------------

list[str] nonVoidTypeMsgs = [
	"Contribution to _ comprehension should not have type `void`"
];

bool nonVoidTypeInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, nonVoidTypeMsgs, pathConfig=pathConfig);

bool nonVoidTypeInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], nonVoidTypeMsgs, pathConfig=pathConfig);

bool nonVoidType(str stmts) =
    checkStatementsAndFilter(stmts, nonVoidTypeMsgs);

 // ---- unsupported ---------------------------------------------------------

list[str] unsupportedMsgs = [
	"Unsupported _"
];

bool unsupportedInModule(str moduleText, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter(moduleText, unsupportedMsgs, pathConfig=pathConfig);

bool unsupportedInModule(loc mloc, PathConfig pathConfig = getDefaultTestingPathConfig())
	= checkModuleAndFilter([mloc], unsupportedMsgs, pathConfig=pathConfig);

bool unsupported(str stmts) =
    checkStatementsAndFilter(stmts, unsupportedMsgs);

// ---- expectReChecks --------------------------------------------------------

bool expectReChecks(str moduleText, list[str] moduleNames, PathConfig pathConfig = pathConfigForTesting(), bool errorsAllowed=false){
	mloc = writeModule(moduleText);
	pathConfig.srcs +=  pathConfigForTesting().srcs;
	mlocs = mloc + [ getModuleLocation(mn, pathConfig) | mn <- moduleNames ];
	return expectReChecks(mlocs, moduleNames, pathConfig=pathConfig, errorsAllowed=errorsAllowed);
}

bool expectReChecks(list[loc] mlocs, list[str] moduleNames, PathConfig pathConfig = pathConfigForTesting(), bool errorsAllowed=false){
	msgs = [ "Checked <nm>" | nm <- moduleNames ];
	return checkModuleAndFilter(mlocs, msgs, matchAll=true, errorsAllowed=errorsAllowed, pathConfig = pathConfig);
}

bool expectReChecksWithErrors(str moduleText, list[str] moduleNames, PathConfig pathConfig = pathConfigForTesting()){
	mloc = writeModule(moduleText);
	return return expectReChecksWithErrors(mloc, moduleNames, pathConfig=pathConfig);
}

bool expectReChecksWithErrors(loc mloc, list[str] moduleNames, PathConfig pathConfig = pathConfigForTesting()){
	msgs = [ "Checked <nm>" | nm <- moduleNames ];
	mlocs = mloc + [ getModuleLocation(mn, pathConfig) | mn <- moduleNames ];
	return checkModuleAndFilter(mlocs, msgs, matchAll=true, errorsAllowed=true, pathConfig=pathConfig);
}
