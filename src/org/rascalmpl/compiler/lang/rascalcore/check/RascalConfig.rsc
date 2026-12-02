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
module lang::rascalcore::check::RascalConfig

/*
    High level configuration of the Rascal checker.
*/

//import lang::rascalcore::check::CheckerCommon;

import lang::rascalcore::check::ADTandGrammar;
import lang::rascalcore::compile::muRascal::AST;

import lang::rascalcore::check::CheckerCommon;
import lang::rascalcore::check::BasicRascalConfig;
import lang::rascalcore::check::ModuleLocations;

import Location;
import util::FileSystem;
import util::Reflective;
import lang::rascalcore::compile::util::Names;
import analysis::typepal::StringSimilarity;
import analysis::typepal::LocationChecks;

import lang::rascalcore::check::DependencyViewer;

import IO;
import List;
import Map;
import Set;
import Relation;
import String;
import util::Memo;

str parserPackage = "org.rascalmpl.core.library.lang.rascalcore.grammar.tests.generated_parsers";

// Define the normalization function to be used in `define` and `defineInScope`
str rascalNormalizeName(str name) = prettyPrintName(name);

//Define the name overloading that is allowed
bool rascalMayOverload(set[loc] defs, map[loc, Define] defines){
    set[IdRole] roles = { defines[def].idRole | def <- defs };
    result = true;
    if({role} := roles){
        result = role notin (role in forbiddenIdRoleOverloading ? forbiddenIdRoleOverloading[role] : {});
    } else {
        for(role <- roles){
            if(any(role2 <- roles, role2 != role, 
                   role2 in (role in forbiddenIdRoleOverloading ? forbiddenIdRoleOverloading[role] : {}))){
                result = false;
                break;
            }
        }
    }

    // oldResult = rascalMayOverloadOld(defs, defines);
    // if(result != oldResult){
    //     println("rascalMayOverload, new: <result>, old: <oldResult>, for <roles>");
    //     for(def <- defs){
    //         println(defines[def]);
    //     }
    //     throw "rascalMayOverload";
    // }
    return result;
}

// // Define the name overloading that is allowed
// bool rascalMayOverloadOld(set[loc] defs, map[loc, Define] defines){
//     bool seenVAR = false;
//     bool seenNT  = false;
//     bool seenLEX = false;
//     bool seenLAY = false;
//     bool seenKEY = false;
//     bool seenALIAS = false;
//     bool seenFUNCTION = false;

//     for(def <- defs){
//         // Forbid:
//         // - overloading of variables/formals/pattern variables
//         // - overloading of incompatible syntax definitions
//         // - alias and most other names
//         switch(defines[def].idRole){
//         case functionId():
//             { if(seenVAR || seenALIAS) return false; seenFUNCTION = true; }
//         case variableId():
//             { if(seenVAR || seenFUNCTION || seenALIAS) return false;  seenVAR = true;}
//         case moduleVariableId():
//             { if(seenVAR || seenFUNCTION || seenALIAS) return false;  seenVAR = true;}
//         case formalId():
//             { if(seenVAR || seenFUNCTION || seenALIAS) return false;  seenVAR = true;}
//         case keywordFormalId():
//             { if(seenVAR || seenFUNCTION || seenALIAS) return false;  seenVAR = true;}
//         case patternVariableId():
//             { if(seenVAR || seenFUNCTION || seenALIAS) return false;  seenVAR = true;}
//         case nonterminalId():
//             { if(seenLEX || seenLAY || seenKEY || seenALIAS){  return false; } seenNT = true; }
//         case lexicalId():
//             { if(seenNT || seenLAY || seenKEY || seenALIAS) {  return false; } seenLEX= true; }
//         case layoutId():
//             { if(seenNT || seenLEX || seenKEY || seenALIAS) {  return false; } seenLAY = true; }
//         case keywordId():
//             { if(seenNT || seenLAY || seenLEX || seenALIAS) {  return false; } seenKEY = true; }
//         case aliasId():
//             { if(seenALIAS ||  seenVAR || seenFUNCTION || seenNT || seenLEX || seenLAY || seenKEY) return false; seenALIAS = true; }
//         }
//     }
//     return true;
// }


// Name resolution filters

set[IdRole] defBeforeUseRoles = {variableId(), moduleVariableId(), formalId(), keywordFormalId(), patternVariableId()};

@memo={expireAfter(minutes=5),maximumSize(1000)}
Accept rascalIsAcceptableSimple(loc def, Use use, Solver s){
    //println("rascalIsAcceptableSimple: *** <use.id> *** def=<def>, use=<use>");
    Define d = s.getDefine(def);
    if(s.isBefore(use.occ, def)){
       if(moduleVariableId() == d.idRole){
            // Module variables should adhere to def before use, unless they are used inside a function.
            for(some_def <- s.getAllDefines(), some_def.idRole == functionId()){
                if(s.isContainedIn(use.occ, some_def.defined)){
                    return acceptBinding();
                }
            }
            return ignoreContinue();
       } else 
       if(!isEmpty(use.idRoles & defBeforeUseRoles) // If we encounter a use before def
                 && s.isContainedIn(def, use.scope)   // in an idRole that requires def before use
                ){                                  // and the definition is in the same scope as the use
            // then only allow this when inside explicitly defined areas (typically the result part of a comprehension)
            if(lrel[loc,loc] allowedParts := s.getStack(key_allow_use_before_def)){
                list[loc] parts = allowedParts[use.scope];
                return !isEmpty(parts) && any(part <- parts, s.isContainedIn(use.occ, part)) ? acceptBinding() : ignoreContinue();
            } else {
                throw "Inconsistent value stored for <key_allow_use_before_def>: <s.getStack(key_allow_use_before_def)>";
            }
        }
    }

    // Uses of a keyword formal inside its initializing expression are rejected
    if(d.idRole == keywordFormalId() && s.isContainedIn(use.occ, d.defined)){
        return ignoreContinue();
    }

    if (d.idRole in {moduleVariableId(), variableId(), patternVariableId()}) {
        for (lrel[loc, loc] disallowedUseRange := s.getStack(key_disallow_use_of_def)
        , ranges:[_, *_] := disallowedUseRange[d.defined]
        , r <- ranges, isContainedIn(use.occ, r)) {
            return ignoreContinue();
        }
    }
    return  acceptBinding();
}

Accept rascalIsAcceptableQualified(loc def, Use use, Solver s){
    // println("rascalIsAcceptableQualified: <def>, <use>");
    assert isRascalLogicalLoc(def): "rascalIsAcceptableQualified: <def>";
    path = def.path;
    i = findLast(path, "/");
    assert i >= 0: " findLast in <path> gives <i>";
    defPath = def.path[..i];
    qualPath = "/" + replaceAll(use.ids[0], "::","/");

    // qualifier and proposed definition are the same?
    if(defPath == qualPath){
       return acceptBinding();
    }

    atype = s.getType(def);
    // Qualifier is a ADT name?

    if(acons(aadt(adtName, _, _), list[AType] _fields, list[Keyword] _kwFields) := atype){
       return use.ids[0] == adtName ? acceptBinding() : ignoreContinue();
    }

    // Qualifier is an ADT and the function is a smart constructor for it,
    // i.e. it returns a value of that ADT. This excludes void, value, node, ...
    if(afunc(AType ret, list[AType] _formals, list[Keyword] _kwFormals) := atype
       && isADTAType(ret) && getADTName(ret) == use.ids[0]){
        return acceptBinding();
    }

    // Qualifier is a Production?

    if(aprod(prod(aadt(adtName, _, _), list[AType] _atypes)) := atype){
       return use.ids[0] == adtName ? acceptBinding() : ignoreContinue();
    }

    // Is there another acceptable qualifier via an extend?
    paths = enhancePathRelation(s.getPaths());
    defPathAsMODID = |rascal+module://<defPath>|;
    qualPathAsMODID = |rascal+module://<qualPath>|;
    if(defPathAsMODID in paths[qualPathAsMODID]<1>){
       //println("acceptBinding: <defPathAsMODID>");
       return acceptBinding();
    }

    return ignoreContinue();
}

Accept rascalIsAcceptablePath(loc _defScope, loc def, Use use, PathRole pathRole, Solver s) {
    if(pathRole == importPath()){
        the_define = s.getDefine(def);
        defIdRole = the_define.idRole;
        // Only data declarations, constructors and visible entities are visible
        if(!(defIdRole == dataId() || defIdRole == constructorId() || the_define.defInfo.vis == publicVis())){
            //println("rascalIsAcceptablePath: <def>, <pathRole>, <use.id> =\> ignoreContinue()");
            return ignoreContinue();
        }
    }
    //println("rascalIsAcceptablePath: <def>, <pathRole>, <use.id> =\> acceptBinding()");
    return acceptBinding();
}

AType rascalInstantiateTypeParameters(Tree selector,
                                      def:aadt(str adtName1, list[AType] formals, SyntaxRole syntaxRole1),
                                      ins:aadt(str adtName2, list[AType] actuals, SyntaxRole syntaxRole2),
                                      AType act,
                                      Solver s){
    nformals = size(formals);
    nactuals = size(actuals);
    if(nformals != nactuals) s.report(error(selector, "Expected %v type parameters for %q, found %v", nformals, adtName1, nactuals));
    if(nformals > 0){
        if(adtName1 != adtName2) throw TypePalUsage("rascalInstantiateTypeParameters: <adtName1> versus <adtName2>");
        bindings = (formals[i].pname : actuals [i] | int i <- index(formals));
        return instantiateRascalTypeParameters(selector, act, bindings, s);
    } else {
        return act;
    }
}

default AType rascalInstantiateTypeParameters(Tree selector, AType formalType, AType actualType, AType toBeInstantiated, Solver s)
    = toBeInstantiated;

tuple[list[str] typeNames, set[IdRole] idRoles] rascalGetTypeNamesAndRole(aprod(AProduction p)){
    return <[getADTName(p.def), "Tree"], {dataId(), nonterminalId(), lexicalId(), layoutId(), keywordId()}>;
}

tuple[list[str] typeNames, set[IdRole] idRoles] rascalGetTypeNamesAndRole(aadt(str adtName, list[AType] parameters, SyntaxRole syntaxRole)){
    return <isConcreteSyntaxRole(syntaxRole) ? [adtName, "Tree"] : [adtName], {dataId(), nonterminalId(), lexicalId(), layoutId(), keywordId()}>;
}

tuple[list[str] typeNames, set[IdRole] idRoles] rascalGetTypeNamesAndRole(acons(aadt(str adtName, list[AType] parameters, SyntaxRole syntaxRole), _, _)){
    return <[adtName], {dataId(), nonterminalId(), lexicalId(), layoutId(), keywordFieldId()}>;
}

//tuple[list[str] typeNames, set[IdRole] idRoles] rascalGetTypeNamesAndRole(fn:afunc(AType ret, list[AType] formals, list[Keyword] kwFormals)){
//    return <[fn.alabel], {keywordFormalId()}>;
//}
default tuple[list[str] typeNames, set[IdRole] idRoles] rascalGetTypeNamesAndRole(AType t){
    return <[], {}>;
}

AType rascalGetTypeInTypeFromDefine(Define containerDef, str selectorName, set[IdRole] idRolesSel, Solver s){
    //println("rascalGetTypeInTypeFromDefine: <containerDef>, <selectorName>");
    //println("commonKeywordFields: <containerDef.defInfo.commonKeywordFields>");
    containerType = s.getType(containerDef.defined);
    if(  fieldId() in idRolesSel
       && selectorName == "top"
       && isStartNonTerminalType(containerType)
       ){
        return getStartNonTerminalType(containerType);
    }
    if(   fieldId() in idRolesSel
       && selectorName == "top"
       && isTreeType(containerType)
       ){
        return containerType;
    }
    if(   keywordFieldId() in idRolesSel
       && selectorName == "src"
       && (isTreeType(containerType) || isNonTerminalAType(containerType))
       ){
        return aloc();
    }

    for(kwf <- containerDef.defInfo.commonKeywordFields){
        if(prettyPrintName(kwf.name) == selectorName){
            return s.getType(kwf.\type);
        }
    }
    throw NoBinding();
}

AType rascalGetTypeInNamelessType(AType containerType, Tree selector, loc scope, Solver s){
    //println("rascalGetTypeInNamelessType: <containerType>, <selector>, <scope>");
    return computeFieldType(containerType, selector, scope, s);
}

bool rascalIsInferrable(IdRole idRole) = idRole in inferrableRoles;

loc findContainer(loc def, map[loc,Define] definitions, map[loc,loc] _scope){
    sc = definitions[def].scope;
    while(definitions[sc]? ? definitions[sc].idRole notin {functionId(), moduleId(), dataId(), constructorId()} : true){
        sc = definitions[sc].scope;
    }
    return sc;
}

bool isOverloadedFunction(loc fun, map[loc,Define] definitions, map[loc, AType] facts){
    fundef = definitions[fun];
    funid = fundef.id;
    funtype = facts[fun];
    for(loc l <- definitions, l != fun, Define def := definitions[l], def.id == funid, def.idRole == functionId()){
        if(comparable(facts[l], funtype)) return true;
    }
    return false;
}

bool rascalReportUnused(loc def, TModel tm){
    return rascalFilterUnused([def], tm) == [def];
}

list[loc] rascalFilterUnused(list[loc] defs, TModel tm) {
    config = tm.config;
    if(!config.warnUnused) return [];

    // Lookup fields only once to save interpreter time (significant)
    warnUnusedFormals = config.warnUnusedFormals;
    moduleLocs = tm.moduleLocs;
    modelName = tm.modelName;
    logical2physical = tm.logical2physical;
    definitions = tm.definitions;
    scopes = tm.scopes;
    facts = tm.facts;

    bool reportFormal(Define define){
       if(!warnUnusedFormals || isWildCard(define.id[0])) return false;
       container = definitions[findContainer(define.defined, definitions, scopes)];
       if(container.idRole == functionId()){
          if(isOverloadedFunction(container.defined, definitions, facts)) return false;
          return  "java" notin container.defInfo.modifiers;
       }
       return false;
    }

    bool filterFormal(loc def) {
        define = definitions[def];
        switch(define.idRole){
            case moduleId():            return false;
            case dataId():              return false;
            case functionId():          { if(isClosureName(define.id)) return false;
                                          if("test" in define.defInfo.modifiers) return false;
                                          if(isWildCard(define.id)) return false;
                                          if(define.defInfo.vis == privateVis()) return true;
                                          container = definitions[findContainer(def, definitions, scopes)];
                                          return container.idRole == functionId() && "java" notin container.defInfo.modifiers;
                                        }
            case constructorId():       return false;
            case fieldId():             return false;
            case keywordFieldId():      return false;
            case formalId():            return reportFormal(define);
            case nestedFormalId():      return reportFormal(define);
            case keywordFormalId():     return reportFormal(define);

            case patternVariableId():   { if(!config.warnUnusedVariables) return false;
                                          return !isWildCard(define.id[0]);
                                        }
            case typeVarId():           return false;
            case variableId():          { if(!config.warnUnusedVariables) return false;
                                          container = definitions[findContainer(def, definitions, scopes)];
                                          if(container.idRole == moduleId() && define.defInfo.vis == publicVis()) return false;
                                          return !(isWildCard(define.id[0]) || define.id == "it");
                                        }
            case moduleVariableId():    return false;
            case annoId():              return false;
            case aliasId():             return false;
            case lexicalId():           return false;
            case nonterminalId():       return false;
            case layoutId():            return false;
            case keywordId():           return false;
        }
        return true;
    }

    bool tryFilterFormal(loc def) {
        try {
            return filterFormal(def);
        } catch NoSuchKey(_): {
            return false;
        }
    }

    if (modelName in moduleLocs) {
        moduleLoc = moduleLocs[modelName];
        moduleLoc = logical2physical[moduleLoc] ? moduleLoc;
        // Assumption: `logical2physical` has already been applied to each `def`
        return [def | loc def <- defs, isContainedIn(def, moduleLoc), tryFilterFormal(def)];
    } else {
        return [];
    }
}

// Extend the path relation by
// - adding transitive edges for extend
// - adding imports of modules extended by an imported module:
//     C imports B, B extends A ==> C imports A
// - adding imports inherited from extended modules:
//     C extends B, B imports A ==> C imports A
rel[loc, PathRole,loc] enhancePathRelation(rel[MODID, PathRole, MODID] paths){
    extendPlus = {<from, to> | <MODID from, extendPath(), MODID to> <- paths}+;
    paths += { <from, extendPath(), to> | <MODID from, MODID to> <- extendPlus};

    imports = {<from, to> | <MODID from, importPath(), MODID to> <- paths};
    paths += { <from, importPath(), to>
             | <MODID from, MODID to> <- imports o extendPlus,
               from != to
             };

    importPlus = {<from, to> | <MODID from, importPath(), MODID to> <- paths};
    paths += { <from, importPath(), to>
             | <MODID from, MODID to> <- extendPlus o importPlus,
               <from, extendPath(), to> notin paths,
               from != to
             };
    return paths;
}

// Enhance TModel before running Solver by 

TModel rascalPreSolver(map[str,Tree] _namedTrees, TModel m){
    // viewDependencies(m);
    return m[paths = enhancePathRelation(m.paths)];
}

void checkOverloading(map[str,Tree] namedTrees, Solver s){
    if(s.reportedErrors()) return;

    set[Define] defines = s.getAllDefines();
    facts = s.getFacts();
    moduleScopes = { t.src | t <- range(namedTrees) };

    funDefs = {<define.id, define> | define <- defines, define.idRole == functionId() };
    funIds = domain(funDefs);
    for(id <- funIds){
        set[Define] defs = funDefs[id];
        if(size(defs) > 1){
            for(d1 <- defs, d2 <- defs, d1.defined != d2.defined,
                   d1.defined in facts, AType t1 := facts[d1.defined],
                   d2.defined in facts, AType t2 := facts[d2.defined],
                   d1.scope in moduleScopes, d2.scope in moduleScopes, size(t1.formals) == size(t2.formals)
                   ){
                if(isEmpty(t1.formals)){
                   msgs = [ error("Nullary function `<id>` should not be overloaded", d1.defined),
                            error("Nullary function `<id>` should not be overloaded", d2.defined)
                          ];
                   s.addMessages(msgs);
                }
                if(isVoidAType(t1.ret) && !isVoidAType(t2.ret)){
                   causes = [ info("Clashing declaration of `<id>`", d2.defined) ];
                   msgs = [ error("Declaration clashes with other declaration of function `<id>` with <facts[d1.defined].ret == avoid() ? "non-`void`" : "`void`"> result type", d1.defined, causes=causes) ];
                   s.addMessages(msgs);
                }
                if(comparableList(t1.formals, t2.formals)){
                    r1 = visit(t1.ret) {case p:aparameter(_,_,closed=true) => p[closed=false] };
                    r2 = visit(t2.ret) {case p:aparameter(_,_,closed=true) => p[closed=false] };
                    if(!comparable(r1, r2)){
                        causes = [ info("the declaration with comparable arguments", d2.defined) ];
                        msgs = [ error("Return type `<prettyAType(t1.ret)>` of function `<id>` is not comparable with return type `<prettyAType(r2)>` of other declaration with comparable arguments", d1.defined, causes=causes) ];
                        s.addMessages(msgs);
                    }

                    list[str] getKwNames(list[Keyword] l) =  [k.fieldType.alabel | Keyword k <- l];

                    if(comparableList(t1.formals, t2.formals)) {
                         t1_kwNames = getKwNames(t1.kwFormals);
                         t2_kwNames = getKwNames(t2.kwFormals);

                         if(t1_kwNames != t2_kwNames){
                            diffkws = t2_kwNames - t1_kwNames;
                            plural = size(diffkws) > 1 ? "s" : "";
                            msgs = [ error("Other declaration of function `<id>` has different keyword parameter<plural> <intercalate(",", [ "`<k>`" | k <- diffkws])> at <d2.defined>", d1.defined) ];
                            s.addMessages(msgs);
                          }
                     }
                 }

                 if((t1 has isTest && t1.isTest) || (t2 has isTest && t2.isTest)){
                    msgs = [ error("Test name `<id>` should not be overloaded", d.defined) | d <- defs ];
                    s.addMessages(msgs);
                }
            }

            defaults = { d | d <- defs, t := facts[d.defined]?afunc(avoid(),[],[]), t.isDefault };
            if(size(defaults) > 1 && all(d1 <- defaults, d2 <- defaults, d1 != d2, d1.scope == d2.scope)){
                msgs = [ info("Multiple defaults defined for function `<id>`, refactor or manually check non-overlap", d.defined) | d <- defaults ];
                s.addMessages(msgs);
            }
        }
    }

    consNameDef = {<define.id, define> | define <- defines, define.idRole == constructorId() };

    consIds = domain(consNameDef);
    for(id <- consIds){
        defs = consNameDef[id];
        allDefs = { d.defined | d <- defs };
        for(d1 <- defs, d2 <- defs,
            d1.defined != d2.defined,
            d1.defined in facts, t1 := facts[d1.defined],
            d2.defined in facts, t2 := facts[d2.defined],
            comparableList(t1.fields, t2.fields),
            ! (isSyntaxType(t1) && isSyntaxType(t2))){

            if(t1.adt == t2.adt  && d1.scope.path == d2.scope.path){
                s.addMessages([error("Constructor `<id>` overlaps with other declaration for type `<prettyAType(t1.adt)>`, see <allDefs - d.defined>", d.defined) | d <- defs ]);
            }
        }
    }
}
void checkOverloadedConstructors(Tree t, Solver s){
    visit(t){
        case current: (Expression) `<Expression expression> ( <{Expression ","}* arguments> <KeywordArguments[Expression] keywordArguments>)`: {
            try {
                tp = s.getType(current);
                if(overloadedAType(rel[loc def, IdRole idRole, AType atype] overloads) := tp){
                    reportConstructorOverload(current, tp, s);
                }
                exptp = s.getType(expression);
                if(isADTAType(tp) && overloadedAType(rel[loc def, IdRole idRole, AType atype] overloads) := exptp){
                    reportConstructorOverload(current, exptp, s);
                }
            }  catch _: ;
        }
    }
}

void reportConstructorOverload(Expression current, overloadedAType(rel[loc def, IdRole idRole, AType atype] overloads), Solver s){
    coverloads = [ovl | ovl <- overloads, isConstructorAType(ovl.atype)];
    if(size(coverloads) > 1) {
        ovl1 = coverloads[0];
        adtNames = { adtName | acons(ret:aadt(adtName, list[AType] _, _),  list[AType] fields, list[Keyword] kwFields) <- overloads<2>};
        qualifyHint = size(adtNames) > 1 ? " you may use <intercalateOr(sort(adtNames))> as qualifier" : "";
        argHint = "<isEmpty(qualifyHint) ? " " : " or ">make argument type(s) more precise";
        msg = error("Constructor `<ovl1.atype.alabel>` is overloaded, maybe<qualifyHint><argHint>",
                         current.src);
        s.addMessages([msg]);
    }
}

void rascalPostSolver(map[str,Tree] namedTrees, Solver s){
    if(!s.reportedErrors()){
       checkOverloading(namedTrees, s);

        for(_mname <- namedTrees){
            addADTsAndCommonKeywordFields(s);
        }

        for (pt <- range(namedTrees)){
            checkOverloadedConstructors(pt, s);
        }
   }
}

// bool isRascalLogicalLoc(loc l)
//     = startsWith(l.scheme, "rascal+");

loc rascalCreateLogicalLoc(Define def, str modelName, PathConfig pcfg){
    if(def.idRole in keepInTModelRoles){
       if(isRascalLogicalLoc(def.defined)) return def.defined;
       moduleName = getRascalModuleName(def.defined, pcfg);
       moduleNameSlashed = replaceAll(moduleName, "::", "/");
       suffix = def.defInfo.md5? ? "$<def.defInfo.md5[0..16]>" : "";
       if(def.idRole == moduleId()){
            return |<"rascal+<prettyRole(def.idRole)>">:///<moduleNameSlashed><suffix>|;
       } else {
            return |<"rascal+<prettyRole(def.idRole)>">:///<moduleNameSlashed>/<reduceToURIChars(def.id)><suffix>|;
       }
     }
     return def.defined;
}

@memo={expireAfter(minutes=5),maximumSize(1000)}
rel[str shortName, str longName] getRascalModuleNames(PathConfig pcfg){
    longNames = {};
    for(srcdir <- pcfg.srcs){
        for(loc mloc <- find(srcdir, "rsc")){
            try {
                longName = getRascalModuleName(mloc, pcfg);
                longNames += <asBaseModuleName(longName), longName>;
            } catch _: ;
        }
    }
    for(libdir <- pcfg.libs){
        for(loc mloc <- find(libdir, "tpl")){
            try {
                longName = getRascalModuleName(mloc, pcfg);
                longNames += <asBaseModuleName(longName), longName>;
            } catch _: ;
        }
    }
    return longNames;
}

list[str] rascalSimilarNames(Use u, TModel tm){
    w = getOrgId(u);
    nw = size(w);
    idRoles = u.idRoles;
    pcfg = tm.config.typepalPathConfig;
    if(moduleId() in idRoles){
        longNames = getRascalModuleNames(pcfg);
        similar = similarWords(w, domain(longNames), tm.config.cutoffForNameSimilarity)[0..10];
        return sort({*longNames[s] | s <- similar }, bool (str a, str b) { return size(a) < size(b); });
    } else {
        vocabulary = { d.orgId | d <- tm.defines, d.idRole in idRoles, isContainedIn(u.occ, d.scope, tm.logical2physical) };
        similar = similarWords(w, vocabulary, tm.config.cutoffForNameSimilarity)[0..10];
        return sort(similar, bool (str a, str b) { return a < b; });
    }
}

RascalCompilerConfig rascalCompilerConfig(PathConfig pcfg,

        str rascalTplVersion          = getCurrentRascalTplVersion(),
        // Control message levels
        bool warnUnused               = true,
        bool warnUnusedFormals        = true,
        bool warnUnusedVariables      = true,
        bool warnUnusedPatternFormals = true,
        bool infoModuleChecked        = false,

        bool errorsAsWarnings         = false,
        bool warningsAsErrors         = false,

        // Debugging options
        bool verbose                  = false,    // for each compiled module, log module name and compilation time
        bool logImports               = false,
        bool logWrittenFiles          = false,   // log location of written files: .constants, .tpl, *.java
        bool logPathConfig            = false,   //  log PathConfig that is used

        loc reloc                     = |noreloc:///|, // Currently unused

        bool optimizeVisit            = true,   // Options for compiler developer
        bool enableAsserts            = true,
        loc license                   = |unknown:///| // License header for generated code
    )
    = tconfig(
        rascalTplVersion              = rascalTplVersion,

        // Compiler options
        warnUnused                    = warnUnused,
        warnUnusedFormals             = warnUnusedFormals,
        warnUnusedVariables           = warnUnusedVariables,
        warnUnusedPatternFormals      = warnUnusedPatternFormals,
        warnUnusedPatternFormals      = warnUnusedPatternFormals,
        infoModuleChecked             = infoModuleChecked,

        errorsAsWarnings              = errorsAsWarnings,
        warningsAsErrors              = warningsAsErrors,

        verbose                       = verbose,
        logImports                    = logImports,
        logWrittenFiles               = logWrittenFiles,
        logPathConfig                 = logPathConfig,

        reloc                         = reloc,
        optimizeVisit                 = optimizeVisit,
        enableAsserts                 = enableAsserts,
        license                       = license,

        // Basic TypePalConfig options
        typepalPathConfig             = pcfg,

        getMinAType                   = AType(){ return avoid(); },
        getMaxAType                   = AType(){ return avalue(); },
        isSubType                     = asubtype,
        getLub                        = alub,

        isInferrable                  = rascalIsInferrable,
        isAcceptableSimple            = rascalIsAcceptableSimple,
        isAcceptableQualified         = rascalIsAcceptableQualified,
        isAcceptablePath              = rascalIsAcceptablePath,

        normalizeName                 = rascalNormalizeName,

        mayOverload                   = rascalMayOverload,

        getTypeNamesAndRole           = rascalGetTypeNamesAndRole,
        getTypeInTypeFromDefine       = rascalGetTypeInTypeFromDefine,
        getTypeInNamelessType         = rascalGetTypeInNamelessType,
        instantiateTypeParameters     = rascalInstantiateTypeParameters,

        preSolver                     = rascalPreSolver,
        postSolver                    = rascalPostSolver,
        reportUnused                  = rascalReportUnused,
        filterUnused                  = rascalFilterUnused,
        createLogicalLoc              = rascalCreateLogicalLoc,
        similarNames                  = rascalSimilarNames
    );
