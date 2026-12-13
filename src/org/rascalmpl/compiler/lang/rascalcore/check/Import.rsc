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
module lang::rascalcore::check::Import

/*
    Check imports, and read/write TPL files.
*/

extend lang::rascalcore::check::CheckerCommon;

import lang::rascalcore::check::RascalConfig;
import lang::rascalcore::check::ADTandGrammar;
import lang::rascalcore::compile::CompileTimeError;
import lang::rascalcore::check::ModuleLocations;

import DateTime;
import IO;
import List;
import ListRelation;
import Location;
import Map;
import Set;
import Relation;
import String;

import analysis::graphs::Graph;
import util::Reflective;
import util::Benchmark;
import lang::rascalcore::compile::util::Names; // TODO: refactor, this is an undesired dependency on compile

ModuleStatus reportSelfImport(rel[loc, PathRole, loc] paths, ModuleStatus ms){
    for(<from, importPath(), from> <- paths){
       // mname = getRascalModuleName(from, ms.pathConfig);
        ms.messages[from] ? {} += {error("Self import not allowed", from)};
        ms = addProperty(from, ms, check_error());
    }
    return ms;
}

ModuleStatus reportCycles(rel[MODID, PathRole, MODID]paths, rel[MODID,MODID] extendPlus, ModuleStatus ms){
    extendCycle = { m | <m, m> <- extendPlus };
    if(size(extendCycle) > 0){
        for(mid <- extendCycle){
            mname = moduleId2moduleName(mid);
            causes = [ info("Part of extend cycle <moduleId2moduleName(emid)>", emid) | emid <- extendCycle ];
            ms.messages[mid] ? {} += {error("Extend cycle not allowed", mid, causes=causes)};
            ms = addProperty(mid, ms, check_error());
        }
    }       
    pathsPlus = {<from, to> | <from, _, to> <- paths}+;

    cyclicMixed = { mid1, mid2 
                  | <mid1, mid2> <- pathsPlus, mid1 != mid2,
                    (  <mid1, importPath(), mid2> in paths && <mid2, extendPath(), mid1> in paths
                    || <mid1, extendPath(), mid2> in paths && <mid2, importPath(), mid1> in paths
                    )
                  };

    for(mid <- cyclicMixed){
        set[loc] cycle = { mid2 |  <mid1, mid2> <- pathsPlus, mid1 == mid, mid2 in cyclicMixed } +
                         { mid1 |  <mid1, mid2> <- pathsPlus, mid2 == mid , mid1 in cyclicMixed };
        if(size(cycle) > 0){
            causes = [ info("Part of mixed import/extend cycle <moduleId2moduleName(eloc)>", eloc) | eloc <- cycle ];

            ms.messages[mid] ? {} += { error("Mixed import/extend cycle not allowed", mid, causes=causes) };
            ms = addProperty(mid, ms, check_error());
        }
    }
    return ms;
}

// Complete a ModuleStatus
//- by checking circular dependencies
//- by adding transitive edges for extend paths and the imports they imply (see enhancePathRelation)
ModuleStatus completeModuleStatus(ModuleStatus ms){
    paths = ms.paths;
    ms = reportSelfImport(paths, ms);

    extendPlus = {<from, to> | <MODID from, extendPath(), MODID to> <- paths}+;
    paths += { <from, extendPath(), to> | <MODID from, MODID to> <- extendPlus };

    // Report cycles on the declared (plus transitive extend) paths, before derived imports are added
    ms = reportCycles(paths, extendPlus, ms);

    ms.paths = enhancePathRelation(paths);                              
    return ms;
}

ModuleStatus getImportAndExtendGraph(set[MODID] moduleIds, RascalCompilerConfig ccfg){
    return completeModuleStatus((newModuleStatus(ccfg) | getImportAndExtendGraph(moduleId, it) | moduleId <- moduleIds));
}

ModuleStatus getImportAndExtendGraph(set[MODID] moduleIds, ModuleStatus ms){
    return completeModuleStatus((ms | getImportAndExtendGraph(moduleId, it) | moduleId <- moduleIds));
}

ModuleStatus getImportAndExtendGraph(MODID moduleId, RascalCompilerConfig ccfg){
    return completeModuleStatus(getImportAndExtendGraph(moduleId, newModuleStatus(ccfg)));
}

ModuleStatus getImportAndExtendGraph(MODID moduleId, ModuleStatus ms){
    assert isModuleId(moduleId): "getImportAndExtendGraph: <moduleId>";
    pcfg = ms.pathConfig;
    qualifiedModuleName = moduleId2moduleName(moduleId);

    if(hasProperty(moduleId, ms, module_dependencies_extracted())){
        return ms;
    }
    ms = addProperty(moduleId, ms, module_dependencies_extracted());

    bool isModified(str m, datetime timestampInBom, PathRole pathRole) {
        mid = moduleName2moduleId(m);
        try {
            srcsFile(m, pcfg, fileConfig());
            return mid in ms.changedModules; // We already know about all changed source files
        } catch _: {
            try {
                libsFile(m, pcfg, fileConfig());
                <mchanged, ms> = isModuleModified(mid, timestampInBom, pathRole, ms);
                return mchanged;
            } catch _: {
                println("Cannot find location of module <m>. Assuming it changed.");
                return true;
            }
        }
    }

    try {
      <found, tm, ms> = getTModelForModule(moduleId, ms);
      if(found){
        allImportsAndExtendsValid = true;
        rel[loc, PathRole] localImportsAndExtends = {};

        if(!ms.moduleLastModified[moduleId]?){
            ms.moduleLastModified[moduleId] = getLastModified(moduleId, ms);
        }

        if(tm.store[key_bom]? && rel[str,datetime,PathRole] bom := tm.store[key_bom]){
           for(<str m, datetime timestampInBom, PathRole pathRole> <- bom){
               mid = moduleName2moduleId(m);
               if(mid != moduleId){
                    localImportsAndExtends += <mid, pathRole>;
               }

               mchanged = isModified(m, timestampInBom, pathRole);
               dependencyChanged = (mid != moduleId) && !isEmpty(ms.changedModules & range(ms.paths[mid]));
               //if(dependencyChanged) println("processing BOM of <qualifiedModuleName> and consider <m>, dependencyChanged: <dependencyChanged>");

               if(dependencyChanged || mchanged){
                    allImportsAndExtendsValid = false;
                    ms = addProperty(mid, ms, rsc_changed());
                    ms = deleteProperty(mid, ms, tpl_uptodate(), checked());
                    ms = deleteProperty(moduleId, ms, tpl_saved());
                    ms.messages[moduleId] = {};
                    if(ms.compilerConfig.verbose){
                        println("--- using <getLastModified(mid, ms)> (most recent) version of <m>,
                                '    older <timestampInBom> version was used in previous check of <qualifiedModuleName>");
                    }
               }
           }

        } else {
            throw "No bill-of-materials found for <moduleId>";
        }
        if(!allImportsAndExtendsValid){ // Check that the source code of qualifiedModuleName is available
            mloc = |unknown:///|(0,0,<0,0>,<0,0>);
            try {
                try {
                    mloc = getRascalModuleLocation(moduleId, ms);
                    if(endsWith(mloc.path, "tpl")){
                        ms = addProperty(moduleId, ms, tpl_from_library());
                    }
                } catch Message err: {
                    ms.messages[moduleId] = { err };
                    ms = addProperty(moduleId, ms, rsc_not_found());
                    return ms;
                }
                if(!isRascalLogicalLoc(mloc) && (mloc.extension != "rsc" || isModuleLocationInLibs(mloc, pcfg))) throw "No src or library module 1"; //There is only a tpl file available
            } catch value _:{
                <incompatible, ms> = isCompatibleBinaryLibrary(tm, ms);
                incompatibleNames = [ getModuleNameFromAnyLogical(imod) | MODID imod <- incompatible ];
                if(!isEmpty(incompatible)){
                    causes = [ info("Module <getModuleNameFromAnyLogical(incomp)> is incompatible with <qualifiedModuleName>",  incomp) | incomp <- incompatible ];
                    txt = "Review of dependencies, reconfiguration or recompilation needed: binary module `<qualifiedModuleName>` depends (indirectly) on incompatible module(s) <intercalateAnd(incompatibleNames)>";
                    msg = error(txt, mloc, causes=causes);
                    
                    tm.messages += [msg];
                    ms.messages[moduleId] ? {} += { msg };

                    txt2 = "Review of dependencies, reconfiguration or recompilation needed: imported/extended binary module `<qualifiedModuleName>` depends (indirectly) on incompatible module(s)";

                    usingModules = {user | <user, moduleId> <- ms.paths<0,2>*};
                    for(user <- usingModules){
                            mloc = getRascalModuleLocation(user, ms);
                            if(!isModuleLocationInLibs(mloc, pcfg)){
                                msg2 = error(txt2, mloc, causes=causes);
                                ms.messages[user] ? {} += { msg2 };
                            }
                    }
                } else {
                    allImportsAndExtendsValid = true;
                    if(ms.compilerConfig.verbose){
                        println("--- reusing tmodel of <qualifiedModuleName> (source not accessible)");
                    }
                }
            }
        }
        if(allImportsAndExtendsValid){
            ms = addProperty(moduleId, ms, tpl_uptodate(), checked(), tpl_saved(), module_dependencies_extracted()); //TODO: maybe check existence of generated java files
            ms.moduleLocs += (moduleName2moduleId(mname) : tm.moduleLocs[mname] | mname <- tm.moduleLocs); // TODO: or not?
            ms.paths += tm.paths;
            ms.messages[moduleId] ? {} += toSet(tm.messages);
            for(<imp, _> <- localImportsAndExtends, hasNotProperty(imp, ms, module_dependencies_extracted())  ){
                ms = deleteProperty(imp, ms, tpl_saved());
                ms = getImportAndExtendGraph(imp, ms);
            }
            return completeModuleStatus(ms);
         }
      }
    } catch RascalTplVersionError(str moduleName, loc tplLoc, str version, str txt):{
        ms = addProperty(moduleName2moduleId(moduleName), ms, tpl_version_error());
        // Need to recheck since TModel uses incompatible TPL version
    }
    if(hasAnyProperty(moduleId, ms, rsc_not_found(), tpl_from_library())){
        if(hasProperty(moduleId, ms, tpl_version_error())){
            iName = moduleId2moduleName(moduleId);
            for(<MODID m, _, moduleId> <- ms.paths){
                mName = moduleId2moduleName(m);
                ms.messages[m] ? {} += { error("For import/extend `<iName>` of `<mName>` is no source available and TPL has wrong version", m) };
            }
        }
        return ms;
    }

    <success, pt, ms> = getModuleParseTree(moduleId, ms);
    if(success){
        <ms, imports_and_extends> = getModulePaths(pt, ms);

        for(<_, _, imp> <- imports_and_extends, hasNotProperty(imp, ms, rsc_not_found())){
            ms = getImportAndExtendGraph(imp, ms);
        }
    } else {
        ms = addProperty(moduleId, ms, rsc_not_found());
    }

    return completeModuleStatus(ms);
}

ModuleStatus getInlineImportAndExtendGraph(Tree pt, RascalCompilerConfig ccfg){
    ms = newModuleStatus(ccfg);
    visit(pt){
        case  Module m: {
            header = m.header;
            body = m.body;
            qualifiedModuleName = prettyPrintName(header.name);
            ms.moduleLocs[moduleName2moduleId(qualifiedModuleName)] = getLoc(m);
            <ms, imports_and_extends> = getModulePaths(m, ms);
        }
    }
    return completeModuleStatus(ms);
}

// Is binary library module compatible with its dependencies (originating from imports and extends)?
tuple[list[MODID], ModuleStatus] isCompatibleBinaryLibrary(TModel lib, ModuleStatus ms){
    libName = lib.modelName;
    set[loc] libLogical = domain(lib.logical2physical);
    set[loc] libDefines = { l | l <- libLogical, getModuleNameFromAnyLogical(l) == libName };
    set[loc] libDependsOn = libLogical - libDefines;
    set[str] libDependsOnModules = { getModuleNameFromAnyLogical(l) | l <- libDependsOn };
    set[loc] dependentsProvide = {};
    for(m <- libDependsOnModules){
       <found, tm, ms> = getTModelForModule(m, ms);
       if(found){
           dependentsProvide += domain(tm.logical2physical);
       }
    }

    unsatisfied = libDependsOn - dependentsProvide;
    
    if(isEmpty(unsatisfied)){
        //println("isCompatibleBinaryLibrary <libName>: satisfied");
        return <[], ms>;
    } else {
        // println("BOM of <lib.modelName>:"); iprintln(lib.store[key_bom]);
        // println("libDependsOn: <size(libDependsOn)>
        //         'dependentsProvide: <size(dependentsProvide)>
        //         'unstatisfied: <size(unsatisfied)>
        //         ");
        // println("isCompatibleBinaryLibrary, <libName> unsatisfied (<unsatisfied>)");
        
        //incompatibleModuleNames = { moduleId2moduleName(u) | u <- unsatisfied };
        return <sort(unsatisfied), ms>;
    }
}

// Example: |rascal+function:///util/Math/round$d80e373d64c01979| ==> util::Math
// Example: |rascal+module:///lang/rascal/syntax/Rascal| -> lang::rascal::syntax::Rascal
str getModuleNameFromAnyLogical(loc l){
    i = findLast(l.path[1..], "/");
    res = (l.scheme == "rascal+module" || i < 0) ? l.path[1..] : l.path[1..i+1];
    res = replaceAll(res, "/", "::");
    //println("getModuleNameFromAnyLogical: <l> -\> <res>");
    return res;
}


tuple[bool, ModuleStatus] importsAndExtendsAreBinaryCompatible(TModel tm, set[MODID] importsAndExtends, ModuleStatus ms){
    moduleName = tm.modelName;
    physical2logical = invertUnique(tm.logical2physical);
    modRequires = {lg | l <- range(tm.useDef), 
                        l in physical2logical, 
                        lg := physical2logical[l], 
                        moduleName != getModuleNameFromAnyLogical(lg)
                  };
    provided = {};
    if(!isEmpty(modRequires)){
        for(m <- importsAndExtends){
            <found, tm, ms> = getTModelForModule(m, ms);
            if(found){
                provided += domain(tm.logical2physical);
            }
        }
    }

    if(isEmpty(modRequires - provided)){
        //println("importsAndExtendsAreBinaryCompatible <moduleName>: satisfied");
        return <true, ms>;
    } else {
        //println("importsAndExtendsAreBinaryCompatible, <moduleName> unsatisfied: <modRequires - provided>");
        return <false, ms>;
    }
}

tuple[ModuleStatus, rel[loc, PathRole, loc]] getModulePaths(Module m, ModuleStatus ms){
    moduleName = unescape("<m.header.name>");
    MODID moduleId = moduleName2moduleId(moduleName);
    imports_and_extends = {};
    for(imod <- m.header.imports, imod has \module){
        iname = unescape("<imod.\module.name>");
        inameId = moduleName2moduleId(iname);
        imports_and_extends += <moduleId, imod is \default ? importPath() : extendPath(), inameId>;
    }
    ms.paths += imports_and_extends;
    return <ms, imports_and_extends>;
}

// ---- Save modules ----------------------------------------------------------

map[str, loc] getModuleScopes(TModel tm)
    = (id: defined | <loc _, str id, str _orgId, moduleId(),  loc defined, DefInfo _> <- tm.defines);

// loc getModuleScope(str qualifiedModuleName, map[str, loc] moduleScopes, PathConfig pcfg){
//     if(moduleScopes[qualifiedModuleName]?){
//         return moduleScopes[qualifiedModuleName];
//     }
//     for(l <- range(moduleScopes)){
//         if(getRascalModuleName(l, pcfg) == qualifiedModuleName){
//             return l;
//         }
//     }
//     throw "No module scope found for <qualifiedModuleName>";
// }

tuple[map[MODID,TModel], ModuleStatus] prepareForCompilation(set[MODID] component, map[MODID,set[MODID]] m_imports, map[MODID,set[MODID]] m_extends, ModuleStatus ms, TModel tm){
    pcfg = ms.pathConfig;

    dependencies_ok = true;
    for(m <- component, hasNotProperty(m, ms, rsc_not_found(), ModuleProperty::ignored())){
        if(hasProperty(m, ms, parse_error())){
            return <(m : tmodel(modelName=moduleId2moduleName(m),messages=toList(ms.messages[m]))) ,ms>;
        }
        for(imp <- m_imports[m] + m_extends[m], hasNotProperty(imp, ms, rsc_not_found()), hasNotProperty(m, ms, ModuleProperty::ignored())){
            if(hasProperty(imp, ms, parse_error()) || hasNotProperty(imp, ms, checked())){
                dependencies_ok = false;
                cause = hasProperty(imp, ms, rsc_not_found()) ? "module not found" : "due to syntax error";
                ms.messages[m] = (ms.messages[imp] ? {}) + error("<imp in m_imports ? "Imported" : "Extended"> module <imp> could not be checked (<cause>)", m);
            }
        }
        if(!dependencies_ok){
            return <(m: tmodel(modelName=moduleId2moduleName(m),messages=toList(ms.messages[m]))), ms>;
        }
    }
    transient_tms = (m : tm | m <- component);
    org_tm = tm;
    for(MODID m <- component, hasNotProperty(m, ms, rsc_not_found(), ModuleProperty::ignored())){
        tm = org_tm;
        mname = moduleId2moduleName(m);
        tm.modelName = mname;

        tm.definitions = ( def.defined : def | Define def <- tm.defines);

        transient_tms[m] = tm;
        <found, tm1, ms> = addGrammar(m, m_imports[m], m_extends[m], transient_tms, ms);
        if(found) { tm = tm1; }
        ms.messages[m] = toSet(tm.messages);
        transient_tms[m] = tm;
    }
    return <transient_tms, ms>;
}

ModuleStatus doSaveModule(set[MODID] component, map[MODID,set[MODID]] m_imports, map[MODID,set[MODID]] m_extends, ModuleStatus ms, map[MODID, TModel] transient_tms, RascalCompilerConfig compilerConfig){
    pcfg = ms.pathConfig;

    component = { m | m <- component, hasNotProperty(m, ms, ModuleProperty::ignored()) };
    if(isEmpty(component)) return ms;

    set[MODID] componentScopes = component;
    map[str, MODID] componentScopesByUri = ();
    set[MODID] filteredModuleScopes = {};
    map[str, MODID] filteredModuleScopesByUri = ();
    loc2moduleName = invertUnique(ms.moduleLocs);

    bool isContainedInComponentScopes(loc inner, map[loc,loc] m){
        inner = m[inner] ? inner;
        return inner.uri in componentScopesByUri && isContainedIn(inner, componentScopesByUri[inner.uri]);
    };

    bool isContainedInFilteredModuleScopes(loc inner, map[loc,loc] m){
        inner = m[inner] ? inner;
        return inner.uri in filteredModuleScopesByUri && isContainedIn(inner, filteredModuleScopesByUri[inner.uri]);
    };

    for(currentModule <- component){
        start_save = cpuTime();
        tm = transient_tms[currentModule];
        <found, tplLoc> = getTPLWriteLoc(currentModule, pcfg);

        imports = m_imports[currentModule];
        extends = m_extends[currentModule];

        bom = makeBom(currentModule, ms);

        // Lookup fields only once to save interpreter time (significant)
        paths = tm.paths;
        facts = tm.facts;
        specializedFacts = tm.specializedFacts;
        useDef = getUseDef(tm);
        logical2physical = tm.logical2physical;
        definitions = tm.definitions;
        scopes = tm.scopes;

        componentScopesByUri = (s.uri: s | loc s <- componentScopes, loc s := logical2physical[s] ? s);

        extendedModuleScopes = {m | MODID m <- extends, hasProperty(m, ms, checked())};
        extendedModuleScopes += {*paths[ems,importPath()] | MODID ems <- extendedModuleScopes}; // add imports of extended modules
        filteredModuleScopes = {m | MODID m <- (currentModule + imports), hasProperty(m, ms, checked())} + extendedModuleScopes;
        filteredModuleScopesByUri = (m.uri: m | loc m <- filteredModuleScopes, loc m := logical2physical[m] ? m);

        TModel m1 = tmodel();
        m1.version = getCurrentTplVersion();
        m1.rascalTplVersion = compilerConfig.rascalTplVersion;
        m1.modelName = moduleId2moduleName(currentModule);
        m1.moduleLocs = (m1.modelName  : currentModule);

        m1.facts = (key : facts[key] | key <- facts, isContainedInFilteredModuleScopes(key, logical2physical));

        m1.specializedFacts = (key : specializedFacts[key] | key <- specializedFacts, isContainedInComponentScopes(key, logical2physical), isContainedInFilteredModuleScopes(key, logical2physical));
        m1.facts += m1.specializedFacts;

        m1.messages = [msg | msg <- tm.messages, isContainedIn(msg.at, currentModule, logical2physical)];
        ms.messages[currentModule] = toSet(m1.messages);

        m1.scopes = (s1: scopes[s1] | s1 <- scopes, isContainedInFilteredModuleScopes(s1, logical2physical));

        m1.store
                = (key_bom : bom);
        m1.store[key_grammar]
                = tm.store[key_grammar] ? grammar({}, ());

        m1.store[key_ADTs]
                = tm.store[key_ADTs] ? {};
        m1.store[key_common_keyword_fields]
                = tm.store[key_common_keyword_fields] ? [];

        m1.paths = { tup | tuple[MODID from, PathRole pathRole, MODID to] tup <- paths, tup.from == currentModule || tup.from in filteredModuleScopes };

        keepRoles = variableRoles + keepInTModelRoles;
        m1.useDef = { <u, d>
                    | <u, d> <- useDef,
                          isContainedIn(u, currentModule, logical2physical)
                       || (definitions[d]? && definitions[d].idRole in keepRoles)
                    };

        // Filter model for current module and replace functions in defType by their defined type

        defs = for(tup:<loc _scope, str _id, str _orgId, IdRole idRole, loc defined, DefInfo _defInfo> <- tm.defines){
                    if( ( idRole in variableRoles ? (  isContainedInComponentScopes(defined, logical2physical)
                                                    )
                                                  : (  idRole in keepInTModelRoles
                                                    && ( isContainedInComponentScopes(defined, logical2physical)
                                                       || isContainedInFilteredModuleScopes(defined, logical2physical)
                                                       )
                                                    )
                        )
                      ){
                            append tup;
                    }
                };

        m1.defines = toSet(defs);

        m1.definitions = ( def.defined : def | Define def <- m1.defines);  // TODO this is derived info, can we derive it later?
        m1.define2id = tm.define2id;
        
        // Remove default expressions and fragments
        // (Relatively expensive: can take >50% of the execution time of this function)
        m1 = removeKwFieldDefaultExp(m1);
        // We need locations from connected components as well as reachable scopes
        m1.logical2physical = (log: logical2physical[log] | log <- logical2physical, isContainedInComponentScopes(log, logical2physical) || isContainedInFilteredModuleScopes(log, logical2physical));
        ms = deleteProperty(currentModule, ms, tpl_saved());
        ms = addTModel(currentModule, m1, ms);
    }
    return ms;
}

@memo
private AType removeKwFieldDefaultExpAType(AType t) {
    return visit (t) {
        case kwField(AType atype, str fieldName, str definingModule, Expression _defaultExp) => kwField(atype, fieldName, definingModule)
    };
}

@memo
private Define removeKwFieldDefaultExpDefine(Define d) {
    DefInfo defInfo = removeKwFieldDefaultExpValue(d.defInfo);
    return d[defInfo = defInfo];
}

private &T removeKwFieldDefaultExpValue(&T v) {
    return top-down-break visit (v) { 
        case AType t => removeKwFieldDefaultExpAType(t)
    };
}

public TModel removeKwFieldDefaultExp(TModel t) {
    void updateDefines() {
        t.defines = {removeKwFieldDefaultExpDefine(d) | Define d <- t.defines };
    }

    void updateFacts() {
        map[loc, AType] facts = t.facts;
        t.facts = (l: removeKwFieldDefaultExpAType(facts[l]) | loc l <- facts);
    }

    void updateSpecializedFacts() {
        map[loc, AType] specializedFacts = t.specializedFacts;
        t.specializedFacts = (l: removeKwFieldDefaultExpAType(specializedFacts[l]) | loc l <- specializedFacts);
    }

    void updateMessages() {
        t.messages = removeKwFieldDefaultExpValue(t.messages);
    }

    void updateStore() {
        t.store = removeKwFieldDefaultExpValue(t.store);
    }

    void updateDefinitions() {
        map[loc, Define] definitions = t.definitions;
        t.definitions = (l: removeKwFieldDefaultExpDefine(definitions[l]) | loc l <- definitions);
    }

    void updateTypePalConfig() {
        t.config = removeKwFieldDefaultExpValue(t.config);
    }

    updateDefines();
    updateFacts();
    updateSpecializedFacts();
    updateMessages();
    updateStore();
    updateDefinitions();
    updateTypePalConfig();
    
    return t;
}