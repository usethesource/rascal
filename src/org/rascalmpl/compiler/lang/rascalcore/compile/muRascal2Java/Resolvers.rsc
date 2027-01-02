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
module lang::rascalcore::compile::muRascal2Java::Resolvers

import lang::rascalcore::compile::muRascal::AST;

extend lang::rascalcore::check::CheckerCommon;
import lang::rascalcore::check::Fingerprint;

import lang::rascalcore::compile::muRascal2Java::JGenie;
import lang::rascalcore::compile::muRascal2Java::Conversions;
import lang::rascalcore::compile::util::Names;

import lang::rascalcore::check::LogicalLocations;

//import lang::rascalcore::compile::muRascal2Java::SameJavaType;

import IO;
import List;
import Location;
//import ListRelation;
import Map;
import Node;
import Relation;
import Set;
import String;
import util::Math;

alias Name_Arity = tuple[str name, int arity];

// Get all functions and constructors from a given tmodel

rel[Name_Arity, Define] getFunctionsAndConstructors(TModel tmodel, set[MODID] module_and_extend_scopes, PathConfig pcfg, JGenie jg){
     if(!tmodel.moduleLocs[tmodel.modelName]?){
        iprintln(tmodel);
        throw "getFunctionsAndConstructors";
     }
     mname = tmodel.modelName;

     overloads0 = {*{ ov 
                    | tuple[loc def, IdRole idRole, AType atype] ov <- ovl.overloads,
                      (ov.idRole == functionId() || ov.idRole == constructorId()) 
                    } 
                  | loc u <- tmodel.facts,
                    /ovl:overloadedAType(rel[loc def, IdRole idRole, AType atype] overloads) := tmodel.facts[u],
                    anyLoc2moduleName(u, pcfg) == mname
                  };
     overloads_used_in_module = {<<def.id, size(tp has formals ? tp.formals : tp.fields)>, def>
                                | tuple[loc def, IdRole idRole, AType atype] ov <- overloads0,
                                  (ov.idRole == functionId() || ov.idRole == constructorId()),
                                  tmodel.definitions[ov.def]?,
                                  Define def := tmodel.definitions[ov.def],
                                  defType(AType tp) := def.defInfo,
                                  !isSyntheticFunctionName(def.id)
                                };

     overloads_created_in_module =
           { <<def.id, size(tp has formals ? tp.formals : tp.fields)>, def>
           | Define def <- tmodel.defines,
             defType(AType tp) := def.defInfo,
             (def.idRole == functionId() && any(me_scope <- module_and_extend_scopes, jg.isContainedIn(def.defined, me_scope))) || def.idRole == constructorId(),
             !(acons(AType adt, list[AType] _, list[Keyword] _) := tp && isNonTerminalAType(adt))
           };
     return overloads_used_in_module + overloads_created_in_module;
}

str varName(muVar(str name, loc _fuid, int pos, AType _, IdRole idRole)){ // duplicate, see CodeGen

    result = asJavaName(name);
    if(name[0] == "$") return result;
    if(pos >= 0 || isWildCard(name)) result += "_<abs(pos)>";
    return result;
}

str varName(muVarKwp(str name, loc _, AType _)){            // duplicate, see CodeGen
    return asJavaName(name);
}

/*****************************************************************************/
/*  Convert an AType to a test for that AType (represented as VType)         */
/*****************************************************************************/

//str vtypeisatype(str e, AType t, JGenie jg) = "<e>.getType().comparable(<jg.shareType(t)>)";

str vtypeisatype(str e, str etype, overloadedAType(rel[loc, IdRole, AType] overloads), JGenie jg)
    = "<e> instanceof IConstructor && <intercalate(" || ", ["((IConstructor)<e>).getConstructorType().equivalent(<jg.accessType(tp)>)" | tp <- overloads<2>])>";

//str vtypeisatype(str e, t:acons(AType adt, list[AType] fields, list[Keyword] kwFields), JGenie jg)
//    = "<e>.getConstructorType().comparable(<jg.shareType(t)>)";

str vtypeisatype(str e, str etype, a:aadt(str adtName, list[AType] parameters, dataSyntax()), JGenie jg) {
    res = "$isSubtypeOf(<etype>, <jg.accessType(a)>)";
    return res;
}


str vtypeisatype(str e, str etype, a:aadt(str adtName, list[AType] parameters, contextFreeSyntax()), JGenie jg) {
    res = "$isNonTerminal(<etype>, <jg.accessType(a)>)";
    return res;
    //return "<e>.getType() instanceof NonTerminalType && ((NonTerminalType) <e>.getType()).getSymbol().equals(<jg.shareConstant(sort(adtName))>)";
}

str vtypeisatype(str e, str etype, aadt(str adtName, list[AType] parameters, lexicalSyntax()), JGenie jg) {
    return "$isNonTerminal(<etype>, <jg.shareConstant(lex(adtName))>)";
    //return "<e>.getType() instanceof NonTerminalType && ((NonTerminalType) <e>.getType()).getSymbol().equals(<jg.shareConstant(lex(adtName))>)";
}

str vtypeisatype(str e, str etype, a:aadt(str adtName, list[AType] parameters, keywordSyntax()), JGenie jg) {
    return "$isNonTerminal(<etype>, <jg.shareConstant(a)>)";
    //return "<e>.getType() instanceof NonTerminalType && ((NonTerminalType) <e>.getType()).getSymbol().equals(<jg.shareConstant(keywords(adtName))>)";
}

default str vtypeisatype(str e, str etype, AType t, JGenie jg) {
    // In theory we should generate here:
    // if(isFunctionAType(t)){
    //     return "$intersectsType(<etype>,<jg.accessType(t)>)";
    // }
    // However, this fails for rguments that have signatures like &T (value input, loc origin)
    // as happens for parse functions as arguments.
    return "$isSubtypeOf(<etype>,<jg.accessType(t)>)";
}

public set[set[Define]] mygroup(set[Define] input, bool (Define a, Define b) similar) {
      remaining = input;
      result = {};
      while(!isEmpty(remaining)){
        d = getFirstFrom(remaining);
        g = d + { e | e <- remaining, similar(e, d) };
        remaining -= g;
        result += {g};
      }
      return result;
    }

bool isVarArgsFunction(AType tp) = isFunctionAType(tp) && tp.varArgs;

// Index of the first variable argument, when the resolver has to make the list of variable arguments
data DefInfo(int firstVarArg = -1);

// A resolver has a fixed arity, but a function tp with variable arguments can be called with other arities as well.
// Get the types of tp as alternative in the resolver for the given arity and types:
// - next to functions without variable arguments, all actuals are passed separately;
// - next to functions with variable arguments, the last actual is a list (see getOverloadedActuals in CodeGen).

set[AType] getVarArgsAlternatives(AType tp, set[AType] types, int arity){
    if(!isVarArgsFunction(tp) || size(tp.formals) - 1 > arity) return {};
    if(any(t <- types, isFunctionAType(t), isVoidAType(t.ret) != isVoidAType(tp.ret))) return {}; // not possible in Java

    fixedFormals = tp.formals[..-1];
    listType = tp.formals[-1];
    elemTypes = [ getElementType(listType) | _ <- [size(fixedFormals) .. arity] ];

    set[AType] alternatives = {};
    if(any(t <- types, !isVarArgsFunction(t))){
        alternatives += tp[formals = fixedFormals + elemTypes][varArgs = false];
    }
    if(size(elemTypes) > 1 && any(t <- types, isVarArgsFunction(t))){
        alternatives += tp[formals = fixedFormals + elemTypes[1..] + listType];
    }
    return alternatives;
}

// Generate all resolvers for a given module

str generateResolvers(MODID moduleId, map[FUNID, MuFunction] fid2muFunction, set[MODID] imports, set[MODID] extends, map[MODID,TModel] tmodels, map[MODID,loc] module2loc, PathConfig pcfg, JGenie jg){
    moduleName = moduleId2moduleName(moduleId);
    module_scope = moduleId;

    loc2module = invertUnique(module2loc);
    module_scopes = imports + extends + moduleId;
    extend_scopes = extends;
    import_scopes = imports;

    module_and_extend_scopes = module_scope + extend_scopes;


    rel[Name_Arity, Define] functions_and_constructors = { *getFunctionsAndConstructors(tmodels[mid], module_and_extend_scopes, pcfg, jg) | mid <- tmodels };

    resolvers = "";
    for(<fname, farity> <- domain(functions_and_constructors), !isClosureName(fname)){
        // Group all functions of same name and arity by scope
        set[Define] defs = functions_and_constructors[<fname, farity>];
        set[AType] types = { tp | def <- defs, defType(AType tp) := def.defInfo };
        defs += { def[defInfo = defType(alt, firstVarArg = size(tp.formals) - 1)]
                | <<fname, _>, Define def> <- functions_and_constructors, defType(AType tp) := def.defInfo,
                  alt <- getVarArgsAlternatives(tp, types, farity) };

        defs_in_disjoint_scopes = mygroup(defs, bool(Define a, Define b) {
                                                    return a.scope notin module_scopes && b.scope notin module_scopes && a.scope == b.scope
                                                           || a.scope in module_scopes && b.scope in module_scopes
                                                           ;
                                              });

        // ... and generate a resolver for each group
        for(sdefs <- defs_in_disjoint_scopes){
            if(any(d <- sdefs, d.scope notin module_scopes)){
                // All local functions treated samw wrt keyword parameters
                resolvers += generateResolver(moduleId, fname, sdefs, fid2muFunction, module_scope, import_scopes, extend_scopes, tmodels[moduleId].paths, tmodels[moduleId], loc2module, pcfg, jg);

            } else {
                // For global functions we differentiate wrt keyword oarameters
                kwpFormals = {};
                for(d <- sdefs, defType(AType tp) := d.defInfo, isFunctionAType(tp)){
                    kwpFormals += <d, tp.kwFormals>;
                }
                with_kwp = {d | <d, kwps> <- kwpFormals, !isEmpty(kwps)};
                without_kwp = sdefs - with_kwp;
                if(mustBeCombined(with_kwp, without_kwp)){
                    with_kwp = sdefs;
                    without_kwp = {};
                }
                resolvers += generateResolver(moduleId, fname, with_kwp, fid2muFunction, module_scope, import_scopes, extend_scopes, tmodels[moduleId].paths, tmodels[moduleId], loc2module, pcfg, jg);
                resolvers += generateResolver(moduleId, fname, without_kwp, fid2muFunction, module_scope, import_scopes, extend_scopes, tmodels[moduleId].paths, tmodels[moduleId], loc2module, pcfg, jg);
            }
        }
    }
    return resolvers;
}

// Overloaded functions with and without keyword parameters are alternatives of each other and need a common resolver.
// Java cannot express this when only some of them return void.

bool mustBeCombined(set[Define] with_kwp, set[Define] without_kwp){
    returns_with = { isVoidAType(tp.ret) | d <- with_kwp, defType(AType tp) := d.defInfo, isFunctionAType(tp) };
    returns_without = { isVoidAType(tp.ret) | d <- without_kwp, defType(AType tp) := d.defInfo, isFunctionAType(tp) };
    return !isEmpty(returns_with) && !isEmpty(returns_without) && size(returns_with + returns_without) == 1;
}

list[MuExp] getExternalRefs(Define fun_def, map[loc, MuFunction] fid2muFunction){
    if(fid2muFunction[fun_def.defined]?){
        fun = fid2muFunction[fun_def.defined];
        return sort({ ev | ev <- fun.externalRefs, ev.pos? ? ev.pos >= 0 : true, ev notin fun.formals });
    } else {
        return [];
    }
}

list[MuExp] getExternalRefs(set[Define] relevant_fun_defs, map[loc, MuFunction] fid2muFunction){
   return sort({ *getExternalRefs(fun_def, fid2muFunction) | fun_def <- relevant_fun_defs });
}

tuple[bool,loc] findImplementingModule(set[Define] fun_defs, set[MODID] import_scopes, set[MODID] extend_scopes, JGenie jg){
    for(s <- import_scopes + extend_scopes){
        if(all(fd <- fun_defs, jg.isContainedIn(fd.defined, s))){
            return <true, s>;
        }
    }
    return <false, |unknown:///|>;

}
// Generate a resolver for a specific function

str generateResolver(MODID moduleId, str functionName, set[Define] fun_defs, map[FUNID, MuFunction] fid2muFunction, MODID module_scope, set[MODID] import_scopes, set[MODID] extend_scopes, Paths paths, TModel tm, map[loc, MODID] loc2module, PathConfig pcfg, JGenie jg){
   
    moduleName = moduleId2moduleName(moduleId);

    module_scopes = range(loc2module);
    logical2physical = tm.logical2physical;

    set[Define] local_fun_defs = {def | def <- fun_defs, /**/jg.isContainedIn(def.defined, module_scope)/*, "test" notin fid2muFunction[def.defined].modifiers*/ };

    nonlocal_fun_defs0 =
        for(def <- fun_defs){
            if(!isEmpty(extend_scopes) && any(ext <- extend_scopes, jg.isContainedIn(def.defined, ext))) append def;
            if(!isEmpty(import_scopes) && any(imp <- import_scopes, jg.isContainedIn(def.defined, imp))) append def;
        };
    nonlocal_fun_defs = toSet(nonlocal_fun_defs0);
    set[Define] relevant_fun_defs = local_fun_defs + nonlocal_fun_defs;
    // Labeled alternatives of syntax definitions cannot be called as constructors
    relevant_fun_defs = { def | def <- relevant_fun_defs, !(defType(AType tp) := def.defInfo && isConstructorAType(tp) && isSyntaxType(tp.adt)) };
    cons_defs = { cdef | cdef <- relevant_fun_defs, defType(AType tp) := cdef.defInfo, isConstructorAType(tp) };

    implementing_module = "";
    if(isEmpty(local_fun_defs)){
        <found, im> = findImplementingModule(relevant_fun_defs, import_scopes, extend_scopes, jg);
        if(found){
            implementing_module = moduleId2moduleName(im);
        }
    }

    relevant_fun_defs -= cons_defs;

    if(isEmpty(relevant_fun_defs)) return "";

    acons_adt = avoid();
    list[AType] acons_fields = [];
    acons_kwfields = [];

    for(cdef <- cons_defs, defType(AType ctp) := cdef.defInfo){
        acons_adt = alub(acons_adt, ctp.adt);
        acons_fields = acons_fields == [] ? ctp.fields : alubList(acons_fields, ctp.fields);
        acons_kwfields += ctp.kwFields;
    }

    acons_fun_type = afunc(acons_adt, acons_fields, acons_kwfields);

    resolver_fun_type = (avoid() | alub(it, tp) | fdef <- relevant_fun_defs, defType(AType tp) := fdef.defInfo);
    resolver_fun_type = isEmpty(relevant_fun_defs) ? acons_fun_type
                                                   : (isEmpty(cons_defs) ? resolver_fun_type
                                                                         : alub(acons_fun_type, resolver_fun_type));
    if(!isFunctionAType(resolver_fun_type)) return "";

    inner_scope = "";

    if(all(def <- relevant_fun_defs, def in local_fun_defs, def.scope notin module_scopes)){
        for(def <- relevant_fun_defs, logicalLoc2moduleName(def.defined) == moduleName/*jg.isContainedIn(def.defined, module_scope)*/){
            fun = fid2muFunction[def.defined];
            if(isFunctionId(fun.scopeIn)){
                inner_scope = "<getFunctionName(fun.scopeIn)>_";
                while(isFunctionId(fun.scopeIn)){
                    fun = fid2muFunction[fun.scopeIn];
                    if(isFunctionId(fun.scopeIn)){
                        inner_scope = "<getFunctionName(fun.scopeIn)>_<inner_scope>";
                    }
                }
                if(!isEmpty(inner_scope)) break;
            }
        }
    }
    resolver_name = "<inner_scope><asJavaName(functionName)>";
    if(!isEmpty(inner_scope)){
        // Distinguish same-named nested functions in different scopes of the same enclosing function
        if(Define def <- relevant_fun_defs, def in local_fun_defs){
            resolver_name += jg.getInnerFunctionSuffix(def.defined);
        }
    }

    fun_kwFormals = acons_kwfields;
    for(def <- relevant_fun_defs, isModuleId(def.scope), def notin cons_defs, defType(AType tp) := def.defInfo){
        if(fid2muFunction[def.defined]?){
            fun = fid2muFunction[def.defined];
            fun_kwFormals += tp.kwFormals;
        } else {
            fun_kwFormals += tp.kwFormals;
        }
    }
    if(!isEmpty(fun_kwFormals)){
        resolver_fun_type = resolver_fun_type[kwFormals=fun_kwFormals];
    }

    resolver_formals_types = [ avalue() | _ <- resolver_fun_type.formals ];
    resolver_arity_formal_types = size(resolver_formals_types);
    resolver_return_type = resolver_fun_type has ret ? resolver_fun_type.ret : resolver_fun_type.adt;

    // Without arguments, only multiple constructors are ambiguous; functions are tried before a constructor (e.g., function NULL() and constructor NULL())
    if(resolver_arity_formal_types == 0 && size(cons_defs) > 1
       || size(relevant_fun_defs) == 0
          && size(cons_defs) > 1
          && (  size(acons_fields) == 1
             || all(int i <- index(acons_fields), int j <- index(acons_fields), i != j, comparable(acons_fields[i], acons_fields[j]))
             )
      ){
        return
            "public <atype2javatype(resolver_return_type)> <resolver_name>(){ // Generated by Resolver
            '  throw new RuntimeException(\"Constructor `<functionName>` is overloaded and can only be called with qualifier\");
            '}
            '";
    }

    resolver_returns_void = isVoidAType(resolver_return_type);
    argTypes = intercalate(", ", ["<atype2javatype(f)> $P<i>" | i <- index(resolver_formals_types), f := resolver_formals_types[i]]);

    actuals = intercalate(", ", ["$P<i>" | i <- index(resolver_formals_types)]);
    body = resolver_returns_void ? "" : "<atype2javatype(resolver_return_type)> $result = null;\n";
    body += "<for(int i <- index(resolver_formals_types)){>Type $P<i>Type = $P<i>.getType();\n<}>";

    kwpActuals = "java.util.Map\<java.lang.String,IValue\> $kwpActuals";
    activeKwpFormals1 = { *fun.ftype.kwFormals
                        | def <- local_fun_defs,
                          fid2muFunction[def.defined]?,
                          fun := fid2muFunction[def.defined]};

    if(hasKeywordParameters(resolver_fun_type) || !isEmpty(activeKwpFormals1)) { //any(def <- local_fun_defs, def.scope != module_scope)){
        argTypes = isEmpty(argTypes) ? kwpActuals : "<argTypes>, <kwpActuals>";
    }

    onlyGlobalFuns = all(fd <- relevant_fun_defs, fd.scope in module_scopes); // Only toplevel functions

    // When (some of) the functions have no keyword parameters, but the resolver has:
    // also generate a variant without keyword parameters that delegates to the resolver.
    resolver_without_kwp = "";
    if(onlyGlobalFuns,
       contains(argTypes, kwpActuals),
       any(def <- relevant_fun_defs, defType(AType tp) := def.defInfo, isFunctionAType(tp), isEmpty(tp.kwFormals))){
        formalsNoKwp = intercalate(", ", ["IValue $P<i>" | i <- index(resolver_formals_types)]);
        actualsWithKwp = isEmpty(actuals) ? "Util.kwpMap()" : "<actuals>, Util.kwpMap()";
        resolver_without_kwp = "public <atype2javatype(resolver_return_type)> <resolver_name>(<formalsNoKwp>){ // Generated by Resolver
                               '   <resolver_returns_void ? "" : "return "><resolver_name>(<actualsWithKwp>);
                               '}
                               '";
    }
    if(!onlyGlobalFuns){
        externalRefs = getExternalRefs(relevant_fun_defs, fid2muFunction);

        if(!isEmpty(externalRefs) ){
            argTypes += (isEmpty(argTypes) ? "" : ", ") +  intercalate(", ", [ /*var.idRole in assignableRoles ?*/ "ValueRef\<<jtype>\> <varName(var)>" /*:  "<jtype> <var.name>_<var.pos>"*/ | var <- externalRefs, jtype := atype2javatype(var.atype)]);
        }
    }

    extends = {<f, t> | <f, extendPath(), t> <- paths }+;

    arg_types = resolver_arity_formal_types == 0 ? [] : toList({ unsetRec(getFunctionOrConstructorArgumentTypes(ta), "alabel") | def <- relevant_fun_defs, defType(AType ta) := def.defInfo });

    if(!isEmpty(implementing_module)){
        if(all(fd <- relevant_fun_defs, fd.scope notin module_scopes)){
            return "";
        }
        if(contains(argTypes, kwpActuals)){
            actuals += isEmpty(actuals) ? "$kwpActuals" : ", $kwpActuals";
        }
        pref = resolver_returns_void ? "" : "return (<atype2javatype(resolver_return_type)>)";
        body = "<pref> <module2field(implementing_module)>.<resolver_name>(<actuals>);";
        resolvers = "public <atype2javatype(resolver_return_type)> <resolver_name>(<argTypes>){ // Generated by Resolver
                    '   <body>
                    '}
                    '";
        return resolvers + resolver_without_kwp;
    }

    arg_types = sort(arg_types, bool (list[AType] a, list[AType] b){ return a != b && asubtypeList(a, b); }); // Most specifc types first

    bool isBeforeLP(loc a, loc b)
        = isBefore(a in logical2physical ? logical2physical[a] : a, b in logical2physical ? logical2physical[b] : b);

    // Order in which alternatives are tried:
    // functions before constructors, non-default before default functions, and within these groups:
    // functions in the current module before imported/extended ones, functions in an extending module
    // before those in the extended module, and functions in the same module in textual order.
    bool funBeforeExtendedBeforeDefaultBeforeConstructor(Define a, Define b){
        if(a == b) return false;
        if(defType(AType ta) := a.defInfo, defType(AType tb) := b.defInfo){
            if(isConstructorAType(ta) != isConstructorAType(tb)) return isConstructorAType(tb);
            if(ta.isDefault != tb.isDefault) return tb.isDefault;
        }
        aLocal = a in local_fun_defs;
        bLocal = b in local_fun_defs;
        if(aLocal != bLocal) return aLocal;

        if(<a.scope, b.scope> in extends) return true;
        if(<b.scope, a.scope> in extends) return false;

        return isBeforeLP(a.defined, b.defined);
    }

    sorted_relevant_fun_defs = sort(relevant_fun_defs, funBeforeExtendedBeforeDefaultBeforeConstructor);

    sorted_default_fun_defs = [ def | def <- sorted_relevant_fun_defs, def.defInfo.atype.isDefault ];

    sorted_nondefault_fun_defs = sorted_relevant_fun_defs - sorted_default_fun_defs;

    map[int, lrel[str,str]] overload_table = ();
    lrel[str,str] defaults_and_constructors = [];

    int getKey(Define def){
        def_type = def.defInfo.atype;
        if(isConstructorAType(def_type) || def.defInfo.firstVarArg == 0) return 0; // the latter has the fingerprint of a list
        return def_type.isConcreteArg ? def_type.concreteFingerprint : def_type.abstractFingerprint;
    }

    // Handle a function or constructor defintion

    void handleDef(Define def){
        inner_scope = "";
        uniqueName = def.idRole == functionId() ? asJavaName(def.defined)
                                                : "<inner_scope><asJavaName(def.id, completeId=false)>";
        def_type = def.defInfo.atype;

        conds = [];
        list[str] call_actuals = [];
        def_type_formals = getFunctionOrConstructorArgumentTypes(def_type);
        for(int i <- index(resolver_formals_types)){
            if(   i < resolver_arity_formal_types 
               //&& unsetRec(def_type_formals[i]) != resolver_formals_types[i]
               //&& !(isFunctionAType(def_type_formals[i]) && !isEmpty(getTypeParameters(def_type_formals[i])))
              ){
                conds += 
                 vtypeisatype("$P<i>", "$P<i>Type", def_type_formals[i], jg);
                //call_actuals += "(<atype2javatype(def_type_formals[i])>) $P<i>";
            } else {
                ;//call_actuals += "$P<i>";
            }
            call_actuals += "(<atype2javatype(def_type_formals[i])>) $P<i>";
        }

        first = def.defInfo.firstVarArg;
        if(first >= 0){ // make the list of variable arguments
            <elems, rest> = def_type.varArgs ? <call_actuals[first..-1], ".concat(<call_actuals[-1]>)"> : <call_actuals[first..], "">;
            call_actuals = call_actuals[..first] + "$RVF.list(<intercalate(", ", elems)>)<rest>";
        }

       actuals_base = intercalate(", ", call_actuals);

       activeKwpFormals = [];
       if(def in relevant_fun_defs /*local_fun_defs*/){
          if(fid2muFunction[def.defined]?){
            fun = fid2muFunction[def.defined];
            activeKwpFormals += fun.ftype.kwFormals;
          } else if(defType(AType tp) := def.defInfo){
            activeKwpFormals += tp.kwFormals;
          }
        }

        actuals_with_kwp = actuals_base;
        if(hasKeywordParameters(def_type) /*|| (def.scope notin module_scopes && !isEmpty(activeKwpFormals))*/){
            actuals_with_kwp = isEmpty(actuals_base) ? "$kwpActuals" : "<actuals_base>, $kwpActuals";
        }

       if(!onlyGlobalFuns){
            externalRefs = getExternalRefs(def, fid2muFunction);
            if(!isEmpty(externalRefs)){
                actuals_with_kwp += (isEmpty(actuals_with_kwp) ? "" : ", ") +  intercalate(", ", [ varName(var) | var <- externalRefs ]);
            }
       }
       key = getKey(def);
        //key = /*def_type.isDefault ? 0 :*/ (def_type.isConcreteArg ? def_type.concreteFingerprint : def_type.abstractFingerprint);

        call_code = base_call = "";
        if(isFunctionAType(def_type)){
            cst = resolver_returns_void ? "" : "(<atype2javatype(resolver_return_type)>)";
            if(jg.isContainedIn(def.defined, module_scope)){
                pref = "";
                if(def.scope != module_scope){
                    for(odef <- fun_defs){
                        if(odef.defined == def.scope){
                            pref = "<asJavaName(odef.id, completeId=false)>_<odef.defined.begin.line>A<odef.defined.offset>_";
                        }
                    }
                }
                call_code = "<cst><pref><uniqueName>(<actuals_with_kwp>)";
            } else if(/*jg.isContainedIn(def.defined, def.scope),*/ def.scope in module_scopes){
                call_code = "<cst><module2field(def.scope)>.<uniqueName>(<actuals_with_kwp>)"; // was uniqueName
            } else {
               return; //do nothing
            }
            if(resolver_returns_void){
                base_call += "try { <call_code>; return; } catch (FailReturnFromVoidException e){};\n";
            } else {
                base_call += "$result = <call_code>;
                             'if($result != null) return $result;";
            }
        } else {
            // The resolver may return a more specific Java type than IConstructor
            ccst = resolver_returns_void ? "" : "(<atype2javatype(resolver_return_type)>)";
            if(ccst == "(IConstructor)" || ccst == "(IValue)") ccst = "";
            if(hasKeywordParameters(def_type)){
                base_call = "return <ccst>$RVF.constructor(<jg.getATypeAccessor(def_type)><atype2idpart(def_type)>, new IValue[]{<actuals_base>}, $kwpActuals);";
            } else {
                base_call = "return <ccst>$RVF.constructor(<jg.getATypeAccessor(def_type)><atype2idpart(def_type)>, new IValue[]{<actuals_base>});";
            }
        }

        all_conds = intercalate(" && ", conds);
        // Default functions come after all non-default ones, also after those that cannot be selected by fingerprint
        if(key == 0 || (def in sorted_default_fun_defs && !isEmpty(defaults_and_constructors))){
            defaults_and_constructors += <all_conds, base_call>;
        } else {
            if(overload_table[key]?){
                overload_table[key] += <all_conds, base_call>;
            } else {
                overload_table[key] = [<all_conds, base_call>];
            }
        }
    }

    // Process all functions

    if(resolver_arity_formal_types == 0){
        for(def <- sorted_nondefault_fun_defs){
            handleDef(def);
        }
    } else {
        for(arg_type <- arg_types){
            for(def <- sorted_nondefault_fun_defs){
                if(unsetRec(getFunctionOrConstructorArgumentTypes(def.defInfo.atype), "alabel") == arg_type)
                    handleDef(def);
            }
        }
    }
    // Default functions are tried after all non-default ones (also for functions without arguments),
    // the ones with a specific first argument first
    specific_default_fun_defs = [ def | def <- sorted_default_fun_defs, getKey(def) != 0 ];
    for(def <- specific_default_fun_defs + (sorted_default_fun_defs - specific_default_fun_defs)){
        handleDef(def);
    }

    // Process all constructors

    for(cdef <- cons_defs){
        handleDef(cdef);
    }

    // Generate calls for one switch case

    str processOverloads(lrel[str conds, str call] overloads){
            calls = "";
            int i = 0;
            while(i < size(overloads)){
                <conds, call> = overloads[i];
                if(isEmpty(conds)){
                        calls += call;
                    i += 1;
                    continue;
                }
                // Share common conditions
                calls_with_same_cond = call;
                constructor_seen = contains(call, "$RVF.constructor");

                while(i < size(overloads) -1 && conds == overloads[i+1].conds){
                    repeated_conses = constructor_seen && contains(overloads[i+1].call, "$RVF.constructor");
                    i += 1;
                    if(repeated_conses){
                        calls_with_same_cond = "throw new RuntimeException(\"Constructor `<functionName>` is overloaded and can only be called with qualifier\");";
                    } else {
                        calls_with_same_cond += "\n<overloads[i].call>";
                    }
                }
                i += 1;
                if(!isEmpty(calls_with_same_cond)){
                    calls += "if(<conds>){
                             '  <calls_with_same_cond>
                             '}\n";
                }
            }
            return calls;
    }

    // Generate all cases

    if(resolver_arity_formal_types > 0){
        switch_cases = "";
        noswitch = size(overload_table) == 1 || resolver_returns_void;

        for(key <- overload_table){
            calls = processOverloads(overload_table[key]);
            if(!isEmpty(calls)){
                switch_cases += noswitch ? "<calls>"
                                  : "\t<(key == 0) ? "\ndefault" : "\ncase <key>">:
                                    '\t\t<calls>\t\tbreak;";
            }
        }
        default_and_constructor_cases = processOverloads(defaults_and_constructors);

        if(noswitch){
            body += switch_cases + default_and_constructor_cases;
        } else {
            if(!isEmpty(switch_cases)){
                body += "switch(Fingerprint.getFingerprint($P0)){
                        '<switch_cases>
                        '}\n";
           }
           body +=  default_and_constructor_cases;
        }
    } else {
        cases = "";
        for(key <- overload_table){
            calls = processOverloads(overload_table[key]);
            if(!isEmpty(calls)){
                cases += calls;
            }
        }
        default_and_constructor_cases = processOverloads(defaults_and_constructors);
        body += cases + default_and_constructor_cases;
    }

    if(isEmpty(cons_defs) || resolver_arity_formal_types > 0){
        body += "\nthrow RuntimeExceptionFactory.callFailed($RVF.list(<intercalate(", ", ["$P<i>" | int i <- index(resolver_formals_types)/*, formal := resolver_formals_types[i]*/ ])>));";
    }
    resolvers = "public <atype2javatype(resolver_return_type)> <resolver_name>(<argTypes>){ // Generated by Resolver
                '   <body>
                '}
                '";

    return resolvers + resolver_without_kwp;
}