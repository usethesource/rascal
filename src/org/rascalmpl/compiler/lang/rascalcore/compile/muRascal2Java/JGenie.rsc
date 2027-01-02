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
module lang::rascalcore::compile::muRascal2Java::JGenie

import IO;
import List;
import Location;
import Map;
import Node;
import Set;
import String;

import lang::rascalcore::compile::muRascal::AST;
import lang::rascalcore::compile::muRascal2Java::CodeGen;
import lang::rascalcore::compile::util::Names;
import lang::rascalcore::compile::Rascal2muRascal::TypeUtils;

import lang::rascalcore::compile::muRascal2Java::Conversions;

extend lang::rascalcore::check::CheckerCommon;

alias JCode = str;

data JGenie
    = jgenie(
        str () getModuleName,
        loc () getModuleLoc,
        void (MuFunction) setFunction,
        MuFunction () getFunction,
        str () getFunctionName,
        bool (MuExp) isDefinedInCurrentFunction,
        AType (loc src) getType,
        str (AType t) getATypeAccessor,
        str (list[loc] srcs) getAccessor,
        Define (loc src) getDefine,
        list[MuExp] (loc src) getExternalRefs,
        bool(AType) hasCommonKeywordFields,
        str(AType atype) shareType,
        str(AType atype) accessType,
        bool(AType atype) isSharedType,
        str(value con) shareConstant,
        str(Symbol, map[Symbol,Production]) shareReifiedConstant,
        tuple[str,str,list[value]] () getConstants,
        bool (str con) isWildCard,
        void(set[MuExp] evars) addExternalRefs,
        void(set[MuExp] lvars) addLocalRefs,
        bool(MuExp var) isRef,
        bool (MuExp var)varHasLocalScope,
        bool (MuExp var)varHasGlobalScope,
        str(str prefix) newTmp,
        void() enterVisit,
        void() leaveVisit,
        str() getTraversalState,
        void(str) addImportedLibrary,
        list[str] () getImportedLibraries,
        bool (loc,loc) isContainedIn,
        str(FUNID funId, str name) getFunctionNameInContext,
        str(loc defined) getInnerFunctionSuffix
      )
    ;
    
JGenie makeJGenie(MuModule m, 
                  map[MODID,TModel] tmodels, 
                  map[MODID,loc] moduleLocs, 
                  map[FUNID, MuFunction] muFunctions){

    map[MODID,str] allLocs2Module = (mid : moduleId2moduleName(mid) | mid <- moduleLocs);
    MuModule currentModule = m;
    str moduleName = m.name;
    MODID moduleId = moduleName2moduleId(moduleName);
    map[AType, map[str,AType]] commonKeywordFieldsNameAndType = m.commonKeywordFields;
    map[value,int] constant2idx = ();
    map[int,value] idx2constant = ();
    list[value] constantlist = [];
    map[AType,str] type2id = ();
    int nconstants = -1;
    int ntypes = -1;
    
    map[ParseTree::Symbol,str] reified_constants = ();
    map[ParseTree::Symbol,map[ParseTree::Symbol,ParseTree::Production]] reified_definitions = ();
    int nreified = -1;
    
    set[MuExp] externalRefs = {};
    set[MuExp] localRefs = {};
    int ntmps = -1;
    int visitDepth = 0;
    set[str] importedLibraries = {};
    
    for(mname <- tmodels){
        checkAllTypesAvailable(tmodels[mname]);
    }
    
    TModel currentTModel = tmodels[moduleId];
    checkAllTypesAvailable(currentTModel);  // TODO: remove
    MODID currentModuleScope = moduleId; //moduleName2moduleId(moduleName);
    str functionName = "$UNKNOWN";
    MuFunction function = muFunction("", |unknown:///|, avalue(), [], [], [], |global-scopeInfo:///|, false, true, false, {}, {}, currentModuleScope, [], (), muBlock([]));               
    
    
    map[FUNID,set[MuExp]] fun2externals = (fun.funId : fun.externalRefs | fun <- range(muFunctions), !isGlobalScope(fun.scopeIn));   
    allPaths = { *(tmodels[mname].paths) | mname <- tmodels};
    
    extendScopesCurrentModule = { mscope.top | <currentModuleScope, extendPath(), mscope> <- allPaths };
    importScopesCurrentModule = { mscope.top | <currentModuleScope, importPath(), mscope> <- allPaths} ;
    flattenedImportScopes = importScopesCurrentModule + { mscope | imp <- importScopesCurrentModule, <imp, extendPath(), mscope> <- allPaths };
    importAndExtendScopes = flattenedImportScopes + extendScopesCurrentModule;
   
    extends = {<a, b> | <a, extendPath(), b> <- allPaths, a in importAndExtendScopes, b in importAndExtendScopes}+;
    sortedImportAndExtendScopes =
        sort(importAndExtendScopes,
            bool(loc a, loc b) { return a != b && <a, b> in extends /*|| <a, importPath(), b> in allPaths*/; });
    JGenie thisJGenie;
   
   bool _isContainedIn(loc inner, loc outer){
        res = isContainedIn(inner, outer, currentTModel.logical2physical);
        // println("JGenie.iscontainedIn: <inner>, <outer> =\> <res>");
        return res;
   }

    loc findDefiningModuleForDef(loc def){
        for(ms <- sortedImportAndExtendScopes){
            if(_isContainedIn(def, ms)){
               return ms;
            }
        }
        throw "findDefiningModuleForDef: <def>";
    }
    
    loc findImportForDef(loc def){
        base = findDefiningModuleForDef(def);
        return base;
    }
    
    str _getModuleName(){
        return currentTModel.modelName;
     }   
    loc _getModuleLoc()
        = currentModuleScope;
        
    void _setFunction(MuFunction fun){
        function = fun;
        functionName = fun.funId.path;
    }
    
    MuFunction _getFunction()
        = function;
    
    str _getFunctionName()
        = functionName;
    
    AType _getType(loc src)
        = currentTModel.facts[src];
        
    str getImportedModuleName(loc def){
        return module2field(allLocs2Module[findImportForDef(def)]);
    }
    
    str _getImportViaExtend(loc def, str mname){
        imod = findImportForDef(def);
        emod = allLocs2Module[def];
        if(emod == mname) return "";
        res = "<module2field(emod)>.";
        return res;
    }
    
    bool b = false;
    @memo
    str _getATypeAccessor(AType t){
        t1 = unsetR(t, "alabel");
        tlabel = t.alabel? ? asUnqualifiedName(t.alabel) : "";
        
        // Instantiated adt will allways come from current module
        if(aadt(adtName,params,_) := t, !isEmpty(params)){
            if(any(p <- params, !isTypeParameter(p))){
                return "";
            }
        }
            
        found_defs = {};
        for(Define def <- range(currentTModel.definitions), def.idRole in (dataOrSyntaxRoles + constructorId())){
            // TODO: the following conditions were originally combined with an ||, but the compiler does not like that
            if(isConstructorAType(t1) && t1 := def.defInfo.atype && def.defInfo.atype.alabel == tlabel){
                found_defs += def;
            } else if(aadt(adtName,ps1,sr) := t1 && aadt(adtName,ps2,sr) := def.defInfo.atype && asubtypeList(ps1, ps2)){
                found_defs += def;
            }
        }
        // Prefer a declaration in the current module
        if(isConstructorAType(t1), any(Define def <- found_defs, def.idRole == constructorId(), _isContainedIn(def.scope, currentModuleScope))){
            return "";
        }
        for(ms <- sortedImportAndExtendScopes){
            for(Define def <- found_defs){
                if(_isContainedIn(def.scope, ms)){
                    defMod = allLocs2Module[ms.top];
                    res = defMod == moduleName ? "" : "<_getImportViaExtend(ms, defMod)><module2field(defMod)>.";
                    if(b)println("getTypeAccessor(<t>) =\> <res>)");
                    return res;
                }
            }
        }
        
        if(b)println("getTypeAccessor(<t>) =\> \"\"");
        return ""; //throw "No accessor found for <t>";
    }
    
    bool importFromSameModule(list[loc] srcs){
        fst = srcs[0].top;
        return all(src <- srcs, fst == src.top) && any(imp <- importScopesCurrentModule, _isContainedIn(srcs[0], imp));
    }
    
    // Access a function via $me, such that overloads in extending modules are taken into account.
    // The interface of a module (the type of $me) does not contain main, so access that directly.
    str viaMe(str jname) = isMainName(jname) ? jname : "$me.<jname>";
    
    @memo
    str _getAccessor(list[loc] srcs){
        assert !isEmpty(srcs);
        // Single src
        if(size(srcs) == 1 || importFromSameModule(srcs)){
            src = srcs[0];
            if(currentTModel.definitions[src]?){
                def = currentTModel.definitions[src];
                if(defType(AType _) := def.defInfo){
                    baseName = asJavaName(def.id);
                    
                    if(isSyntheticFunctionName(def.id)){
                        return baseName;
                    } else if(_isContainedIn(def.defined, currentModuleScope)){
                        if(def.scope != currentModuleScope){    // inner function
                            fun = muFunctions[def.defined];
                            return _getFunctionNameInContext(fun.scopeIn, fun.name) + _getInnerFunctionSuffix(def.defined);
                        }
                        // A module that extends the current module may add overloads: dispatch via $me
                        return def.idRole == functionId() ? viaMe(baseName) : baseName;
                    } else {
                        res = def.scope in extendScopesCurrentModule ? viaMe(baseName)
                                                        : "<getImportedModuleName(def.defined)>.<baseName>";
                        return res;
                    }
                 }
            }
            for(MODID ms <- sortedImportAndExtendScopes){
                if(tmodels[ms].definitions[src]?){
                    def = tmodels[ms].definitions[src];
                    if(defType(AType _) := def.defInfo){
                        baseName = asJavaName(def.id);
                        
                        if(isSyntheticFunctionName(baseName)){
                            return baseName;
                        }
                        if(_isContainedIn(def.defined, currentModuleScope)){
                            return def.idRole == functionId() && def.scope == currentModuleScope ? viaMe(baseName) : baseName;
                        } else {
                            return def.scope in extendScopesCurrentModule ? viaMe(baseName)
                                                             : "<getImportedModuleName(def.defined)>.<baseName>";
                        }
                     }
                 }
            }
            throw "No accessor found for <src>";
        }
        // Multiple srcs
    
        unknown = "???_getAccessor_name_not_found_???<srcs>"; 
        name = unknown;                                      // Find of definition
        set[Define] fun_defs = {};
        for(MODID mid <- tmodels){
            for(loc src <- srcs){
                if(tmodels[mid].definitions[src]?){
                    fun_defs += tmodels[mid].definitions[src];
                }
            }
        }

        name = getOneFrom(fun_defs).id;
        jname = asJavaName(name);

        if(isSyntheticFunctionName(name)){
            return name;
        }

        scopes =  {d.scope | d <- fun_defs};

        if(size(scopes) == 1){
            scope = getSingleFrom(scopes);
            if(isModuleId(scope)){
                if(scope == currentModuleScope){
                    // A module that extends the current module may add overloads: dispatch via $me
                    return all(d <- fun_defs, d.idRole == functionId()) ? viaMe(jname) : jname;
                } else {
                    return "<module2field(scope)>.<jname>";
                }
            } else if(isFunctionId(scope)){
                return _getFunctionNameInContext(scope, jname) + _getInnerFunctionSuffix(getOneFrom(fun_defs).defined);
            }
        }
       
        scopeIn = definedInInnerScope(srcs);
        
        if(!isGlobalScope(scopeIn)){
            return "<scopeIn>_<jname>";
        }
        
        if(any(d <- srcs, _isContainedIn(d, currentModuleScope))){
            return viaMe(jname);
        }
        alternative_defined_in_extended_module = any(d <- srcs, ms <- extendScopesCurrentModule, _isContainedIn(d, ms));
        if(alternative_defined_in_extended_module){
            return viaMe(jname);
        }
        
       return jname;
    }

    // Nested functions with the same name may be declared in different scopes of the same
    // enclosing function, e.g. the two branches of an if-then-else. They get the same
    // name in context and hence their resolvers would clash. Give each such scope a unique suffix.
    // This has only be observed in the wild in lang::rascal::tests::basic::Functions::noCodeClone
    @memo
    str _getInnerFunctionSuffix(loc defined){
        if(!currentTModel.definitions[defined]? || !muFunctions[defined]?) return "";
        def = currentTModel.definitions[defined];
        if(isModuleId(def.scope)) return "";
        enclosing = muFunctions[defined].scopeIn;
        if(!isFunctionId(enclosing)) return "";
        scopes = sort({ d.scope | Define d <- range(currentTModel.definitions),
                                  d.idRole == functionId(), d.id == def.id,
                                  muFunctions[d.defined]?, muFunctions[d.defined].scopeIn == enclosing });
        if(size(scopes) <= 1) return "";
        return "_<indexOf(scopes, def.scope)>";
    }

    str _getFunctionNameInContext(FUNID context, str jname){
        assert isFunctionId(context);
        current = context;
        prefix = getFunctionName(current);
        while(muFunctions[current]?){
            fun = muFunctions[current];
            current = fun.scopeIn;
            if(isFunctionId(current)){
                prefix = "<getFunctionName(current)>_<prefix>";
            }
        }
        return "<prefix>_<asJavaName(jname)>";
    }
    
    loc definedInInnerScope(list[loc] srcs){
        scopeIn = |global-scope:///|;
        for(d <- srcs){
            if(_isContainedIn(d, currentModuleScope)){
                if(muFunctions[d]?){
                    fun = muFunctions[d];
                    if(isGlobalScope(fun.scopeIn)) return fun.scopeIn;
                    scopeIn = fun.scopeIn;
                }
            } else {
                return |global-scope:///|;
            }
        }
        return scopeIn;
    }
    
    Define _getDefine(loc src){
        for(mname <- tmodels){
                if(tmodels[mname].definitions[src]?){
                    res = tmodels[mname].definitions[src];
                    return res;
                }
        }
        throw "getDefine <src>";
    }
    
    list[MuExp] _getExternalRefs(loc src){
        if(fun2externals[src]?){
            fun = muFunctions[src];
            evars = _isContainedIn(src, currentModuleScope) ? fun2externals[src] : {};
            res = sort([var | var <- evars, var.pos? ? var.pos >= 0 : true, var notin fun.formals /*, !isVarDeclaredInFun(var, fun)*/ ]);
            return res;
        }
        return [];
    }
    
    bool _isDefinedInCurrentFunction(MuExp var){
        map[loc, Define] definitions = currentTModel.definitions;
        for(d <- definitions, def := definitions[d], var.name == def.id, _isContainedIn(def.scope, function.src), def.idRole in variableRoles){
            return true;
        }
        return false;
    }
       
    bool _hasCommonKeywordFields(AType ctype){
        switch(ctype){
            case aadt(_,_,_):
                return commonKeywordFieldsNameAndType[ctype]?;
            case acons(AType adt, _, _): 
                return commonKeywordFieldsNameAndType[adt]?;
            default: 
                return false;
        }
    }
    
    void shareSubtypes(AType atype){
        atype1 = atype; // ensure this is a read only variable; TODO: compiler should do this.
        bottom-up visit(atype){
            case AType t: if(t != atype1){
                if(AType a: aadt(str adtName, list[AType] parameters, SyntaxRole _) := t){
                    acc = _getATypeAccessor(t);
                    res = prefixADT(getUniqueADTName(a)); 
                    type2id[unset(t, "alabel")] = res; //"<acc><res>";
                } else if(acons(AType _, list[AType] _, list[Keyword] _) := t){
                        ;
                } else if(atypeList(_) := t){
                        ;
                } else if(!type2id[t]?){
                    ntypes += 1;
                    c = "$T<ntypes>";
                    type2id[t] = c;
                }
            }
        }
    }
    
    str _shareType(AType atype){
        couter = "";
        if(type2id[atype]?){
            return type2id[atype];
        } else if(a: aadt(str adtName, list[AType] parameters, SyntaxRole _) := atype){
            res = prefixADT(getUniqueADTName(a));  
            couter = res;
            type2id[unset(atype, "alabel")] = res;                  
        } else if(c:acons(AType _, list[AType] _, list[Keyword] _)  := atype){
            couter = atype2idpart(c);
            atype = atype[alabel=asUnqualifiedName(atype.alabel)];
            type2id[atype] = couter;
        } else if(overloadedAType(rel[loc def, IdRole role, AType atype] overloads) := atype){
            ovl_lub = (avoid() | alub(it, t) | t <- overloads.atype);
            if(!type2id[ovl_lub]?) {
                ntypes += 1;
                couter = "$T<ntypes>";
                type2id[ovl_lub] = couter;
            }
            shareSubtypes(ovl_lub);
            
            ut = unset(atype, "alabel");
            if(type2id[ut]?) return type2id[ut];
            ntypes += 1;
            couter = "$T<ntypes>";
            type2id[ut] = couter;
        } else {
            ut = unset(atype, "alabel");
            if(type2id[ut]?) return type2id[ut];
            ntypes += 1;
            couter = "$T<ntypes>";
            type2id[ut] = couter;
        }
        shareSubtypes(atype);
       
        return couter;
    }
    
    bool _isSharedType(AType atype){
        return type2id[atype]?;
    }
    
    str _shareConstant(value v) {
        c = -1;
        
        //v = unsetR(v, "src");
        
        if (constant2idx[v]?) {
            idx = constant2idx[v];
          return "((<value2outertype(v)>)$constants.get(<idx>)<inlineComment(v)>)";
        }
        else {
          nconstants += 1;
          c = nconstants; //"$C<nconstants>";
          constant2idx[v] =  c; //"((<value2outertype(v)>)$constants[<c>])";
          constantlist += v;
          idx2constant[c] = v;
        }
        
        if (Symbol _ := v || Production _ := v || Tree _ := v || map[&X,&Y] _ := v) {
            visit (v) {
              case value e: {
                //e = unsetR(e, "src");
                if (!constant2idx[e]?, Symbol _ := e || Production _ := e || Tree _ := e) {
                  nconstants += 1;
                  d = nconstants; //"$C<nconstants>";
                  constant2idx[e] = d; //"((<value2outertype(v)>)$constants[<d>])";
                  constantlist += e;
                  idx2constant[d] = e;
                }
              }
            }
        }
        
        return "((<value2outertype(v)>)$constants.get(<c>)<inlineComment(v)>)";
    }
    
    str _shareReifiedConstant(Symbol t, map[Symbol, Production] definitions){
        if(reified_constants[t]?) return reified_constants[t];
        nreified += 1;
        c = "$R<nreified>";
        reified_constants[t] = c;
        _shareConstant(t);
        _shareConstant(definitions);
        reified_definitions[t] = definitions;
        return c;
    }
    
    tuple[str,str, list[value]] _getConstants() {
        str tdecls = "";
        str tinits = "";
        str consinits = "";
        str adtinits_instantiate = "";
        str adtinits_noparam = "";
        str adtinits_param = "";
        str kwpTypeDecls = "";
        done = {};
        declared_ADT_names = {};
        declared_NT_names = {};
        parameterized_ADTs = { a | a:aadt(str adtName, list[AType] parameters, SyntaxRole _) <- getADTs(), !isEmpty(parameters), all(p <- parameters, isTypeParameter(p)) };
        instantiated_Cons = { c | /c:acons(AType adtType, list[AType] fields, list[Keyword] kwpFields) := currentTModel.facts + currentTModel.specializedFacts, !isEmpty(adtType.parameters), all(p <- adtType.parameters, !isTypeParameter(p)) };
        
        for(c <- instantiated_Cons){
            _shareType(c);
        }
        // Generate type constants in the right declaration order, such that
        // they are always declared before they are used in the list of type fields
        
        bool simpler(AType a, AType b) {
            if(a == b || /b := a) return false;
            if(/a := b) return true;
            return isAtomicAType(a) && !isAtomicAType(b);
        }
        
        sorted_types = sort(domain(type2id), simpler);
        //assert isSorted(sorted_types, less=simpler) : "Not properly sorted: <sorted_types>";
        //println("sorted_types:"); for(t <- sorted_types) println(t);
        smap = (dataSyntax()       : "$adt",
                contextFreeSyntax(): "$sort",
                lexicalSyntax()    : "$lex",
                layoutSyntax()     : "$layouts",
                keywordSyntax()    : "$keywords");
        for(t <- sorted_types){
            bottom-up visit(t) {
              case AType s:
                    if (s notin done, s in type2id) {
                      if(a:aadt(str adtName, list[AType] parameters, SyntaxRole sr) := s){
                            aname = getUniqueADTName(a);
                            if(aname notin declared_ADT_names){
                                declared_ADT_names += {aname};
                                asr = smap[sr];
                                tdecls += "public final io.usethesource.vallang.type.Type <type2id[s]>;\t/*<s>*/\n";
                                if(asr in {"$sort", "$lex"}){
                                    declared_NT_names += {aname};
                                    tdecls += "public final io.usethesource.vallang.type.Type <asNTName(type2id[s])>;\t/*<s>*/\n";
                                }
                                adtdef = "";
                                if(isEmpty(parameters)){
                                    adtdef = "<asr>(\"<adtName>\")";
                                    adtinits_noparam += "<asr in {"$sort", "$lex"} ? asNTName(type2id[s]) : type2id[s]> = <adtdef>;\n";
                                    if(asr in {"$sort", "$lex"}){
                                        adtinits_noparam += "<type2id[s]> = $adt(\"<adtName>\");\n";
                                    }
                                } else {
                                    if(s in parameterized_ADTs || all(p <- parameters, !isTypeParameter(p))){
                                        tparams = "new Type[] { <intercalate(", ", [ type2id[unset(par, "alabel")] | par <- parameters])> }";
                                        vparams = "$RVF.list(<intercalate(", ", [ atype2IValue(par, ()) | par <- parameters])>)";
                                        switch(sr){
                                             case dataSyntax():        adtdef = "$parameterizedAdt(\"<adtName>\", <tparams>)";
                                             case contextFreeSyntax(): adtdef = "$parameterizedSort(\"<adtName>\", <tparams>, <vparams>)";
                                             case lexicalSyntax():     adtdef = "$parameterizedLex(\"<adtName>\", <tparams>, <vparams>)";
                                         }
                                        tinits += "<asr in {"$sort", "$lex"} ? asNTName(type2id[s]) : type2id[s]> = <adtdef>;\n";
                                        if(asr in {"$sort", "$lex"}){
                                            adtinits_param += "<type2id[s]> = $TF.abstractDataType($TS, \"<adtName>\", <tparams>);\n";
                                         }
                                    } else {
                                        bindings = [];
                                        padt = a;
                                        for(pa <- parameterized_ADTs){
                                            if(pa.adtName == adtName && size(parameters) == size(pa.parameters)) {                                               
                                                for(int i <- index(parameters)){
                                                    if(!type2id[parameters[i]]?){
                                                        println("<parameters[i]> not found");
                                                    }
                                                    bindings += "<type2id[pa.parameters[i]]>, <type2id[parameters[i]]>";
                                                }
                                                padt = pa;
                                                break;
                                            }
                                        }
                                        adtinits_instantiate += "<prefixADT(aname)> = <_getATypeAccessor(padt)><asADTName(adtName)>_<size(parameters)>.instantiate(java.util.Map.of(<intercalate(", ", bindings)>));\n";
                                    }
                                }
                            } else if(isEmpty(parameters), smap[sr] in {"$sort", "$lex"}, aname notin declared_NT_names){
                                // Data type and nonterminal with the same name: the ADT_ type is already declared,
                                // but the NT_ type is still needed.
                                declared_NT_names += {aname};
                                tdecls += "public final io.usethesource.vallang.type.Type <asNTName(type2id[s])>;\t/*<s>*/\n";
                                adtinits_noparam += "<asNTName(type2id[s])> = <smap[sr]>(\"<adtName>\");\n";
                            }
                        } else if(c:acons(AType adtType, list[AType] fields, list[Keyword] kwpFields) := s,
                                !isSyntaxType(adtType)){
                            isLocal = isEmpty(_getATypeAccessor(s));
                            if(isLocal){
                                cname = atype2idpart(c);                                 
                                hasFieldNames = all(fld <- fields, !isEmpty(fld.alabel));
                                fieldDecls = hasFieldNames ? [ "<atype2vtype(fld,thisJGenie)>, \"<fld.alabel>\"" | fld <- fields ] : [ "<atype2vtype(fld, thisJGenie)>" | fld <- fields ];
                                adt_name = prefixADT(getUniqueADTName(adtType));
                               
                                tdecls += "public final io.usethesource.vallang.type.Type <type2id[s]>;\t/*<s>*/\n";
                                consinits += "<cname> = $TF.constructor($TS, <adt_name>, \"<asUnqualifiedName(c.alabel)>\"<isEmpty(fieldDecls) ? "" : ", <intercalate(", ", fieldDecls)>">);\n";
                                for(kwpField <- kwpFields){
                                    kwpTypeDecls += "$TS.declareKeywordParameter(<cname>,\"<kwpField.fieldType.alabel>\", <_getATypeAccessor(kwpField.fieldType)><atype2vtype(kwpField.fieldType, thisJGenie)>);\n";
                                }
                            }
                        } else if(acons(AType adtType, _, _) := s, isSyntaxType(adtType)){
                            ; // Don't generate constructors for syntactic types: vallang constructors require an ADT
                        } else {
                            tdecls += "public final io.usethesource.vallang.type.Type <type2id[s]>;\t/*<s>*/\n";
                            tinits += "<type2id[s]> = <atype2vtype(s, thisJGenie)>;\n";
                        }
                        done += {s};
                    }
            }
        }
        
        tinits = adtinits_noparam + tinits + adtinits_param + adtinits_instantiate + consinits;
        rdecls = "";
        rinits = "";
        for(t <- reified_constants){
               rdecls += "public final IConstructor <reified_constants[t]>;\t/*<t>*/\n";
               rinits += "<reified_constants[t]> = $RVF.reifiedType(<value2IValue(t, constant2idx)>, <value2IValue(reified_definitions[t], constant2idx)>);\n";
        }       
        return <"<tdecls><rdecls>",
                "<tinits><rinits><kwpTypeDecls>",
                constantlist
               >;
    }
    
    str _accessType(AType tp){
        nm = isNonTerminalAType(tp) ? asNTName(_shareType(tp)) : _shareType(tp);
        return "<_getATypeAccessor(tp)><nm>";
    }
    
    bool _isWildCard(str con){
        if(/.*get\(<idx:[0-9]+>\)/ := con){
            i = toInt(idx);
            if(idx2constant[i]?){
                return idx2constant[i] == "_";
            }
        }   
        return false;
    }
    
    void _addExternalRefs(set[MuExp] vars){
        externalRefs += vars;
    }
        
    void _addLocalRefs(set[MuExp] vars){
        localRefs += vars;
    }
   
   bool varIn(MuExp var, set[MuExp] refs)
        = !isEmpty(refs) 
           && any(er <- refs, er.name == var.name, er.fuid == var.fuid, var.pos?, er.pos == var.pos, var.pos != -1);
    
    bool _isRef(MuExp var) { 
        var1 = unsetRec(var, "alabel"); 
        return (varIn(var1, function.externalRefs) || varIn(var1, localRefs));
    }
    
    bool _varHasLocalScope(MuExp var) = var.pos >= 0 && var.fuid == function.funId;
    bool _varHasGlobalScope(MuExp var) = var.pos < 0;
    
    str _newTmp(str prefix){
        ntmps += 1;
        return "$<prefix><ntmps>";
    }
    
    void _enterVisit(){
        visitDepth += 1;
    }
    
    void _leaveVisit(){
        visitDepth -= 1;
    }
    
    // Name of the TraversalState of the innermost visit; Java does not allow nested visits to use the same name
    str _getTraversalState()
        = visitDepth <= 1 ? "$traversalState" : "$traversalState<visitDepth>";
    
    void _addImportedLibrary(str lib){
        importedLibraries += lib;
    }
    
    list[str] _getImportedLibraries(){
        return toList(importedLibraries);
    }
    
    thisJGenie = 
           jgenie(
                _getModuleName,
                _getModuleLoc,
                _setFunction,
                _getFunction,
                _getFunctionName,
                _isDefinedInCurrentFunction,
                _getType,

                _getATypeAccessor,
                _getAccessor,
                _getDefine,
                _getExternalRefs,
                _hasCommonKeywordFields,
                _shareType,
                _accessType,
                _isSharedType,
                _shareConstant,
                _shareReifiedConstant,
                _getConstants,
                _isWildCard,
                _addExternalRefs,
                _addLocalRefs,
                _isRef,
                _varHasLocalScope,
                _varHasGlobalScope,
                _newTmp,
                _enterVisit,
                _leaveVisit,
                _getTraversalState,
                _addImportedLibrary,
                _getImportedLibraries,
                _isContainedIn,
                _getFunctionNameInContext,
                _getInnerFunctionSuffix
            );
    
     //thisJGenie.shareType(anode([]));   // Add types that can be implicitly defined by lubbing overloaded functions
     //thisJGenie.shareType(anum());
     //thisJGenie.shareType(avalue());
     return thisJGenie;
}

// ---- casting ---------------------------------------------------------------

str castArg(AType t, str x) = isValueAType(t) ? x : (startsWith(x, "((<atype2javatype(t)>)(") ? x : "((<atype2javatype(t)>)(<x>))");
str cast(AType t, str x) = "(<castArg(t,x)>)";

// --- removing src annos

public &T  unsetR(&T x, str keywordParameter) = visit(x) { 
  case node n => unset(n, keywordParameter)
};
