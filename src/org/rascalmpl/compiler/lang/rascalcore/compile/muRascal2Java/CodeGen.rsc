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
module lang::rascalcore::compile::muRascal2Java::CodeGen

/*
 * Translate a muRascal module to Java
 */

import lang::rascalcore::compile::muRascal::AST;

extend lang::rascalcore::check::CheckerCommon;

import Location;
import List;
import Relation;
import Set;
import String;
import Map;
import Node;
import IO;
import Type;
import util::Math;
import util::Reflective;
import util::UUID;

import lang::rascalcore::compile::muRascal2Java::Primitives;

import lang::rascalcore::compile::muRascal2Java::JGenie;
import lang::rascalcore::compile::muRascal2Java::Conversions;
import lang::rascalcore::compile::muRascal2Java::Tests;
import lang::rascalcore::compile::muRascal2Java::Interface;
import lang::rascalcore::compile::muRascal2Java::Resolvers;
import lang::rascalcore::compile::Rascal2muRascal::TypeUtils;

import lang::rascalcore::compile::util::Names;

bool debug = false;

// ---- globals ---------------------------------------------------------------

map[FUNID, MuFunction] muFunctions = ();

int naux = 0;

// ---- muModule --------------------------------------------------------------

// Generate code and test class for a single Rascal module

// The TModels of imported/extended modules are passed in by the caller, since modules in the same
// (cyclic) component do not yet have a saved TPL file during code generation.
tuple[JCode, JCode, JCode, list[value]] muRascal2Java(MuModule m, TModel tm, map[MODID,TModel] tmodels, ModuleStatus ms){
    moduleName = m.name;
    MODID moduleId = moduleName2moduleId(moduleName);

    map[MODID,loc]moduleLocs = ms.moduleLocs;
    PathConfig pcfg = ms.pathConfig;
    naux = 0;
    locsModule = invertUnique(moduleLocs);
    module_scope = moduleLocs[moduleId];

    extends = { mid | <moduleId, extendPath(), mid> <- tm.paths };
    imports = { mid | <moduleId, importPath(), mid> <- tm.paths };
    imports += { mid | imp <- imports, <imp, extendPath(), mid> <- tm.paths};
    
    // Iteratively propagate external dependencies of functions
    muFunctions = (f.funId : f | f <- m.functions);
    list[MuFunction] functions = m.functions;
    solve(functions){
        functions  = [ addTransitiveRefs(f) | f <- functions ];
    }
    for(int i <- index(functions)){
        f = functions[i];
        f.externalRefs = { er | er <- f.externalRefs, er.fuid != f.funId };
        functions[i] = f;
    }
    m.functions = functions;
    
    muFunctions = (f.funId : f | f <- functions);
 
    jg = makeJGenie(m, tmodels, moduleLocs, muFunctions);
    resolvers = generateResolvers(moduleId, muFunctions, imports, extends, tmodels, moduleLocs, pcfg, jg);
    
    map[loc,AType] facts = tm.facts;
    cons_in_module = { def.defInfo.atype | Define def <-range(tm.definitions), def.idRole == constructorId(), jg.isContainedIn(def.scope, module_scope) }
                     + { t | loc k <- facts, /AType t:acons(AType adt, list[AType] fields, list[Keyword] kwFields) := facts[k],
                           !isEmpty(adt.parameters), any(p <- adt.parameters, !isTypeParameter(p))
                       };
    adt_in_module = getADTs();
    
    declareTypes(adt_in_module, cons_in_module, jg);
    bool hasMainFunction = false;
    str mainName = "main";
    AType mainType = avoid();
    bool isMainType(AType atype){
        assert isFunctionAType(atype);
        argTypes = getFunctionOrConstructorArgumentTypes(atype);
        return argTypes == [] || [alist(astr())] := argTypes;

    }
    MuFunction mainFunction;
    for(f <- m.functions){
        if(isOuterScopeName(f.scopeIn) && isMainName(f.name) && isMainType(f.ftype)) {
            hasMainFunction = true;
            mainFunction = f;
            mainType = f.ftype;
            mainName = asJavaName(f.funId);
        }
        jg.addExternalRefs(f.externalRefs); //TODO: remove both?
        jg.addLocalRefs(f.localRefs);
    }
 
    className = asClassName(moduleName);  
    baseClassName = asBaseClassName(moduleName); 
    packageName = asPackageName(moduleName, pcfg);
    baseInterfaceName = asBaseInterfaceName(moduleName);
    
    module_variables  = "<for(var <- m.module_variables){>
                        'public <trans(var, jg)><}>";
            
    str constantKwpDefaults = "";
    str constantKwpDefaultsInit = "";
    str function_decls = "";
    
    for(f <- m.functions){
        <f_constantKwpDefaults, f_constantKwpDefaultsInit, f_code> = trans(f, jg);
        constantKwpDefaults += f_constantKwpDefaults;
        constantKwpDefaultsInit += f_constantKwpDefaultsInit;
        function_decls += f_code;
    }
                    
    library_decls     = "<for(class <- jg.getImportedLibraries()){>
                        'final <asQualifiedClassName(class)> <asBaseClassName(class)>; // TODO: asBaseClassName will generate name collisions if there are more of the same name in different packages
                        '<}>";
    
    // The constructor of a library class may look up types and constructors of this module in $TS,
    // therefore library_inits should come after constant_inits (that declares them) and before
    // module_var_inits (that may call library functions).
    library_inits     = "<for(class <- jg.getImportedLibraries()){>
                        '<asBaseClassName(class)> = $initLibrary(\"<asQualifiedClassName(class)>\"); 
                        '<}>";
    module_implements =  "implements <intercalate(",", [ "\n\t<module2interface(ext,pcfg)>" | ext <- moduleName + extends])>";
                        
    module_imports    = "<for(imp <- imports + extends, contains(module2class(imp), ".")){>
                         'import <module2class(imp)>;
                        '<}>";
                       
    imp_ext_decls     = "<for(imp <- imports + extends){>
                        'public final <asClassRef(imp, pcfg)> <module2field(imp)>;<}>
                        '";
                           
    module_ext_inits  = "<for(ext <- extends){>
                        '<module2field(ext)> = <module2class(ext)>.extend<asBaseClassName(ext)>(this);
                        '<}>";
    module_var_inits =  "<for(exp <- m.initialization){><trans(exp, jg)><}>";
    <constant_decls, constant_inits, constants> = jg.getConstants();
    
    packagePath = replaceAll(asPackagePath(moduleName),".","/");
    constantsFile = "<getCompiledPackage(moduleName, pcfg)>/<isEmpty(packagePath) ? "" : "<packagePath>/"><baseClassName>.constants";
  
    class_constructor = "public <baseClassName>(RascalExecutionContext rex){
                        '    this(rex, null);
                        '}
                        '
                        'public <baseClassName>(RascalExecutionContext rex, Object extended){
                        '   super(rex);
                        '   this.$me = extended == null ? this : (<baseInterfaceName>)extended;
                        '   ModuleStore mstore = rex.getModuleStore();
                        '   mstore.put(<asClassRef(moduleName, pcfg)>.class, this);
                        '   <for(imp <- imports, imp notin extends){>
                        '   mstore.importModule(<asClassRef(imp, pcfg)>.class, rex, <asClassRef(imp, pcfg)>::new);<}> 
                        '   <for(imp <- imports, imp notin extends){>
                        '   <module2field(imp)> = mstore.getModule(<asClassRef(imp, pcfg)>.class);<}> 
                        '   <for(ext <- extends){>
                        '   <module2field(ext)> = mstore.extendModule(<asClassRef(ext, pcfg)>.class, rex, <asClassRef(ext, pcfg)>::new, $me);<}>
                      
                        '   <for(imp <- imports+extends){>
                        '   $TS.importStore(<module2field(imp)>.$TS);<}>
                        '   <if(isEmpty(constants)){>expectNoConstantsFile(this.getClass(), \"<constantsFile>\");<} else {>
                        '   $constants = readBinaryConstantsFile(this.getClass(), \"<constantsFile>\", <size(constants)>, \"<md5Hash(constants)>\");<}>
                        '   <constant_inits>
                        '   <library_inits>
                        '   <module_var_inits>
                        '   <constantKwpDefaultsInit>
                        '}";
    
    externalArgs = "";                 
    if(hasMainFunction && !isEmpty(mainFunction.externalRefs)){
      externalArgs = intercalate(", ", [ newValueRef(var.name, jtype, var.name, jg) /*"new ValueRef\<<jtype>\>(<var.name>)"*/ | var <- mainFunction.externalRefs, var.pos >= 0, jtype := atype2javatype(var.atype)]);
    }              
        
    main_method = "public static void main(String[] args) {
                  '  throw new RuntimeException(\"No function `main` found in Rascal module `<m.name>`\");
                  '}";
                    
    if (hasMainFunction) {
      mainIsVoid     = mainFunction.ftype.ret == avoid();
      hasListStrArgs = [alist(astr())] := mainFunction.ftype.formals;
      hasDefaultArgs = mainFunction.ftype.kwFormals != [];
    
      main_method = "public static void main(String[] args) {
                    '  long start_time = System.currentTimeMillis();
                    '  RascalExecutionContext rex = new RascalExecutionContext(new InputStreamReader(System.in), new PrintWriter(System.out), new PrintWriter(System.err), null, null);
                    '  <baseClassName> instance = new <baseClassName>(rex);
                    '  long init_time = System.currentTimeMillis();
                    '  <if (!hasListStrArgs && !hasDefaultArgs) {>
                    '  <if (!mainIsVoid) {>IValue res = <}>instance.<mainName>();
                    '  <}><if (hasListStrArgs) {>
                    '  <if (!mainIsVoid) {>IValue res = <}>instance.<mainName>(java.util.Arrays.stream(args).map(a -\> instance.$RVF.string(a)).collect(instance.$RVF.listWriter()));
                    '  <}><if (hasDefaultArgs) {>
                    '  <if (!mainIsVoid) {>IValue res = <}>instance.<mainName>($parseCommandlineParameters(\"<baseClassName>\", args, <atype2vtype(atuple(atypeList([kw.fieldType | Keyword kw <- mainFunction.ftype.kwFormals])), jg)>));
                    '  <}>
                    '  long end_time = System.currentTimeMillis();
                    '  <if (!mainIsVoid) {>if (res == null) {
                    '     throw new RuntimeException(\"Main function failed\"); 
                    '  } else {
                    '     System.out.println(res);
                    '  }
                    '  System.err.println(\"Running <className>: init: \" + (init_time - start_time) + \" ms, exec: \" + (end_time - init_time) + \" ms, total: \" + (end_time - start_time) + \" ms\"); 
                    <}>
                    '}";
    }
  
    preamble =  "// Java code generated by Rascal compiler <getRascalVersion()> at <now()>
                 '// *** DO NOT EDIT ***\n";

    license = ms.compilerConfig.license;
    if(exists(license)){
        try {
            lines = readFileLines(license);
            preamble = "<preamble><for(ln <- lines){>// <ln>\n<}>";
        } catch _:
            preamble += "// *** Could not read license file <license>";
    } else {
        preamble += "// NO LICENSE";
    }

    the_class =         "<preamble>
                        '<if(!isEmpty(packageName)){>package <packageName>;<}>
                        'import java.io.PrintWriter;
                        'import java.io.StringWriter;
                        'import java.io.InputStreamReader;
                        'import java.io.PrintWriter;
                        'import java.util.*;
                        'import java.util.regex.Matcher;
                        'import io.usethesource.vallang.*;
                        'import io.usethesource.vallang.type.*;
                        'import org.rascalmpl.runtime.*;
                        'import org.rascalmpl.runtime.RascalExecutionContext;
                        'import org.rascalmpl.runtime.function.*;
                        'import org.rascalmpl.runtime.traverse.*;
                        'import org.rascalmpl.runtime.utils.*;
                        'import org.rascalmpl.exceptions.RuntimeExceptionFactory;
                        'import org.rascalmpl.exceptions.Throw; 
                        'import org.rascalmpl.runtime.RascalExecutionContext;
                        'import org.rascalmpl.interpreter.control_exceptions.Filtered;
                        'import org.rascalmpl.types.NonTerminalType;
                        'import org.rascalmpl.types.RascalTypeFactory;
                        'import org.rascalmpl.util.ExpiringFunctionResultCache;
                        'import org.rascalmpl.values.RascalValueFactory;
                        'import org.rascalmpl.values.ValueFactoryFactory;
                        'import org.rascalmpl.values.parsetrees.ITree;
                        'import org.rascalmpl.values.parsetrees.TreeAdapter;
                        '
                        '<module_imports>
                        '
                        '@SuppressWarnings(\"all\")
                        'public class <baseClassName> 
                        '    extends
                        '        org.rascalmpl.runtime.$RascalModule
                        '    <module_implements> {
                        '
                        '    private final <baseInterfaceName> $me;
                        '    <if(!isEmpty(constants)){>private final IList $constants;<}>
                        '    <constantKwpDefaults>
                        '    <imp_ext_decls>
                        '    <library_decls>
                        '    <module_variables>
                        '    <constant_decls>
                        '    <class_constructor>
                        '    <resolvers>
                        '    <function_decls>
                        '    <main_method>
                        '}";
                       
      the_test_class = generateTestClass(preamble, packageName, baseClassName, m.functions, jg);
      
      the_interface = generateInterface(preamble, moduleName, packageName, m.functions, imports, extends, tmodels, pcfg, jg);
      
      return <the_interface, the_class, the_test_class, constants>;
}

str newValueRef(str name, str jtype, str code, JGenie jg)
    = "new ValueRef\<<jtype>\>(\"<asJavaName(name)>\", <code>)";
    
str newValueRef(str vname, AType atype, v:muVar(str name, loc _, int pos, AType _, IdRole idRole), JGenie jg){
    jtype = atype2javatype(atype);
    res = jg.isRef(v) ? "new ValueRef\<<jtype>\>(\"<vname>\", <varName(v, jg)>.getValue())" : newValueRef(vname, jtype, varName(v, jg), jg)
    ;
    return res;
}

default str newValueRef(str name, AType atype, MuExp exp, JGenie jg)
    = "new ValueRef\<<atype2javatype(atype)>\>(\"<asJavaName(name)>\", <transWithCast(atype,exp,jg)>)";
    
set[MuExp] filteredExternalRefs(MuFunction fun)
    = { ev | ev <- fun.externalRefs, !isVarDeclaredInFun(ev, fun), !isExtendedFormal(ev, fun) };
    
MuFunction addTransitiveRefs(MuFunction fun){
    usedFunDefs = {};
    visit (fun.body){
      case muFun(FUNID uid, AType _atype): usedFunDefs += uid;
      case muOFun(list[FUNID] uids, AType atype): usedFunDefs += toSet(uids);
    }
    usedFuns = { muFunctions[uid] | loc uid <- usedFunDefs, muFunctions[uid]? };
    
    externalRefs = { *filteredExternalRefs(f) | f <- usedFuns };
    
    deltaExternalRefs = externalRefs - fun.externalRefs ;
    deltaLocalRefs =  { e | e <- externalRefs, e.fuid == fun.funId } - fun.localRefs;
    if(!(isEmpty(deltaExternalRefs))){
        fun.externalRefs += deltaExternalRefs;
        muFunctions[fun.funId] = fun;
    }
    if(!(isEmpty(deltaLocalRefs))){
        fun.localRefs += deltaLocalRefs;
        muFunctions[fun.funId] = fun;
    }
    return fun;
}


void declareTypes(set[AType] ADTs, set[AType] constructors, JGenie jg){
    for(a <- ADTs) jg.shareType(a);
    for(c <- constructors) jg.shareType(c);
}

JCode makeConstructorCall(AType consType, list[str] actuals, list[str] kwargs, JGenie jg){
    acc = jg.getATypeAccessor(consType);
    a2i = atype2idpart(consType);
    if(!isEmpty(kwargs)){
        return "$RVF.constructor(<jg.getATypeAccessor(consType)><atype2idpart(consType)>, new IValue[]{<intercalate(", ", actuals)>}, <kwargs[0]>)";
    } else {
     return "$RVF.constructor(<jg.getATypeAccessor(consType)><atype2idpart(consType)>, new IValue[]{<intercalate(", ", actuals)>})";
    }
}

// ---- muModuleVar ----------------------------------------------------------

JCode trans(MuModuleVar var, JGenie _jg){
       return "<atype2javatype(var.atype)> <asJavaName(var.name)>;";
}

// ---- muFunction ------------------------------------------------------------

bool constantDefaults(lrel[str name, AType atype, MuExp defaultExp] kwpDefaults){
    return all(<str _, AType _, MuExp defaultExp> <- kwpDefaults, muCon(_) := defaultExp);
}

tuple[str argTypes, str constantKwpDefaults, str constantKwpDefaultsInit, str nonConstantKwpDefaults, str refInits] getArgTypes(MuFunction fun, JGenie jg){   
    shortName = asJavaName(fun.funId); 

    argTypeList = [];
    refInits = "";
    formalsUsedAsRef =  {ev | ev <- fun.externalRefs + fun.localRefs, isExtendedFormal(ev, fun)};
    for(i <- index(fun.formals)){
        formal = fun.formals[i];
        jtype = atype2javatype(fun.ftype.formals[i]);
        vname = varName(fun.formals[i], jg);
        if(muVar(str fname, loc ffuid, int fpos, _, _) := formal,
           any(muVar(fname, ffuid, fpos, _, _) <- formalsUsedAsRef)){
            aux = "$aux_<vname>";
            argTypeList += "<jtype> <aux>";
            refInits += "ValueRef\<<jtype>\> <vname> = <newValueRef(vname, jtype, aux, jg)>;\n";
        } else {
            argTypeList += "<jtype> <vname>";
        }
    }

    argTypes = intercalate(", ", argTypeList);
   
    kwpActuals = "";
    kwpDefaults = fun.kwpDefaults;
    constantKwpDefaults = "";
    constantKwpDefaultsInits = "";
    nonConstantKwpDefaults = "";
    externals = "";
  
    if(!isEmpty(kwpDefaults)){
        translatingKwpDefaults = true;
        kwpActuals = "java.util.Map\<java.lang.String,IValue\> $kwpActuals";
        if(constantDefaults(kwpDefaults)){
            
            kwpDefaultsName =  "$kwpDefaults_<shortName>";
            mapCode = "Util.kwpMap(<intercalate(", ", [ *["\"<unescape(key)>\"", trans(defaultExp,jg)] | <str key, AType _, MuExp defaultExp> <- kwpDefaults ])>);";
            
            constantKwpDefaults = "final java.util.Map\<java.lang.String,IValue\> <kwpDefaultsName>;\n";
            constantKwpDefaultsInits = "<kwpDefaultsName> = <mapCode>\n";
            nonConstantKwpDefaults = "java.util.Map\<java.lang.String,IValue\> $kwpDefaults = <kwpDefaultsName>;\n";
         } else {            
            nonConstantKwpDefaults =  "java.util.Map\<java.lang.String,IValue\> $kwpDefaults = Util.kwpMap();\n";
            for(<str name, AType tp, MuExp defaultExp> <- kwpDefaults){
                escapedName = asJavaName(name);
                nonConstantKwpDefaults += "<trans(muConInit(muVar("$kwpDefault_<escapedName>",|global-scope:///|, 10, tp,  keywordFieldId()), defaultExp),jg)>$kwpDefaults.put(\"<escapedName>\", $kwpDefault_<escapedName>);";
            }
         }
         translatingKwpDefaults = false;
         // Keyword parameters that are referred to by inner functions are shared with them via a ValueRef
         for(muVarKwp(str name, loc _, AType tp) <- sort(capturedKwps(fun))){
            jtype = atype2javatype(tp);
            nonConstantKwpDefaults += "final ValueRef\<<jtype>\> <asJavaName(name)> = <newValueRef(name, jtype, kwpLookup(name, tp), jg)>;\n";
         }
    } else if(!isGlobalScope(fun.scopeIn) /*&& !isClosureName(fun.name)*/){
        ;
    }
    
    if(isClosureName(shortName)){
        ;
    } else {
        if(!isEmpty(fun.kwpDefaults) && /*!isEmpty(fun.keywordParameterRefs) &&*/ !contains(argTypes, "$kwpActuals")){
            kwpActuals = "java.util.Map\<java.lang.String,IValue\> $kwpActuals";
    }
    }
    if(!isEmpty(fun.externalRefs) && !isGlobalScope(fun.scopeIn)){
        externals = intercalate(", ", [ "ValueRef\<<atype2javatype(var.atype)>\> <varName(var, jg)>" 
                                       | var <- sort(fun.externalRefs)
                                       , var.pos? ? var.pos >= 0 : true
                                       , !isExtendedFormal(var, fun)
                                       , !isVarDeclaredInFun(var, fun)
                                      ]);
    }
    if(!isEmpty(kwpActuals)){
        argTypes = isEmpty(argTypes) ? kwpActuals : "<argTypes>, <kwpActuals>";
    }
    if(!isEmpty(externals)){
        argTypes = isEmpty(argTypes) ? externals : "<argTypes>, <externals>";
    }
            
    return <argTypes, constantKwpDefaults, constantKwpDefaultsInits, nonConstantKwpDefaults, refInits>;
}

tuple[int secondsTimeout, int maxSize] getMemoSettings(str memoString){
    secondsTimeout = -1;
    maxSize = -1;
    if(/maximumSize\(<s:[0-9]+>\)/ := memoString) {
        maxSize = toInt(s);
    }
    if(/expireAfter\(<params:[^)]*>\)/ := memoString){
        switch(params){
        case /seconds\s=\s<s:[0-9]+>/:
            secondsTimeout = toInt(s);
        case /minutes\s=\s<s:[0-9]+>/:
            secondsTimeout = 60 * toInt(s);
        case /hours\s=\s<s:[0-9]+>/:
            secondsTimeout = 3600 * toInt(s);
        }
    }
    return <secondsTimeout, maxSize>;
}

str getMemoCache(MuFunction fun)
    = "$memo_<asJavaName(fun.funId)>";
    
tuple[str constantKwpDefaults, str constantKwpDefaultsInit, JCode jcode] trans(MuFunction fun, JGenie jg){
    
    if(!jg.isContainedIn(fun.src, jg.getModuleLoc())) return <"", "", "">;
    
    if(ignoreForCompiler(fun.tags)) return <"", "", "">;
    
    ftype = fun.ftype;
    jg.setFunction(fun);
    
    shortName = asJavaName(fun.funId);
    
    visibility = "public "; // isSyntheticFunctionName(shortName) ? "private " : "public "; $getkw_ should be public
    uncheckedWarning = "";
    if(afunc(AType _, list[AType] _, list[Keyword] _) := ftype){
        returnType = atype2javatype(ftype.ret);
        <argTypes, constantKwpDefaults, constantKwpDefaultsInits, nonConstantKwpDefaults, refInits> = getArgTypes(fun, jg);
        removeRedeclaredKwps = "";
        
        memoCache = "";
        if(fun.isMemo){
            <secondsTimeout, maxSize> = getMemoSettings(fun.tags["memo"] ? "");
            memoCache = "private final ExpiringFunctionResultCache\<IValue\> <getMemoCache(fun)> = new ExpiringFunctionResultCache\<IValue\>(<secondsTimeout>, <maxSize>);\n";
        }
        body = trans2Void(fun.body, jg);
        containsVisit = /muVisit(_,_,_,_,_) := fun.body;
        if(containsVisit){
            body = "try {
                   '    <body>
                   '} catch (ReturnFromTraversalException e) {
                   '    return <returnType == "void" ? "" : "(<returnType>) e.getValue()">;
                   '}\n";
        }
                
        return <constantKwpDefaults, 
                constantKwpDefaultsInits,
                "// Source: <fun.src> 
                '<memoCache><visibility><returnType> <shortName>(<argTypes>){ 
                '    <refInits>
                '    <nonConstantKwpDefaults><removeRedeclaredKwps>
                '    <body>
                '}\n\n">;
    } else
        throw "trans MuFunction: <ftype>";
}

JCode call(MuFunction fun, list[str] actuals, JGenie _jg){
    return "<asJavaName(fun.funId)>(<intercalate(", ", actuals)>)";
}

JCode trans(muComment(str text), JGenie jg)
    = "/* <text> */";

// ---- muNoValue -------------------------------------------------------------

JCode trans(muNoValue(), JGenie jg) = "null";

// ---- muCon -----------------------------------------------------------------                                       

JCode trans(muCon(value v), JGenie jg) = jg.shareConstant(v);

JCode trans(muATypeCon(AType t, map[AType, set[AType]] definitions), JGenie jg) {
    // here we translate the types back to the old symbols, to be able
    // to bootstrap on the old parser generator, and also the client code
    // that use the definitions in the Type and ParseTree modules.
    return jg.shareReifiedConstant(atype2symbol(t), adefinitions2definitions(definitions));
} 
                      
// Keyword parameter defaults are computed before $typeBindings is declared (and before any type parameter is bound)
bool translatingKwpDefaults = false;

JCode trans(muFun(FUNID uid, AType ftype), JGenie jg){
    nformals = size(ftype.formals);
    sep = nformals > 0 ? "," : "";
    fname = getFunctionName(uid);
    
    needs_no_cast = !(muFunctions[uid]? && isClosureName(muFunctions[uid].name));
   
    formals = intercalate(", ", ["$<fname>_<i>" | i <- [0..nformals]]);
  
    actuals = intercalate(", ", ["<needs_no_cast ? "" : "(<atype2javatype(ftype.formals[i])>)">$<fname>_<i>" | i <- [0..nformals]]);
    
    if(!isEmpty(ftype.kwFormals)){
        // actuals = isEmpty(actuals) ?  "$kwpActuals" : "<actuals>, $kwpActuals";
        actuals = isEmpty(actuals) ?  " Util.kwpMap()" : "<actuals>,  Util.kwpMap()";
    } 
    
    externalRefs = jg.getExternalRefs(uid);
    ext_actuals = actuals;
    if(!isEmpty(externalRefs)){
        ext_actuals = "";
        if(muFunctions[uid]?){
            fun = muFunctions[uid];
            ext_actuals = intercalate(", ", [getExternalAsArg(var, fun.scopeIn, jg) | var <- externalRefs]);
        } else {
           ext_actuals = intercalate(", ", [ var.idRole notin assignableRoles ? "<var.name><var.pos? ? ("_<var.pos>") : "">" : newValueRef(var.name, var.atype, var, jg) | var <- externalRefs ]);
        }
        ext_actuals = isEmpty(actuals) ? ext_actuals : "<actuals>, <ext_actuals>";
    }
    
    funInstance = "new TypedFunctionInstance<nformals>\<IValue<sep><intercalate(",", ["IValue" | int _ <- [0..nformals]] )>\>";
    
    reta = isVoidAType(ftype.ret) ? "" : "return ";
    retb = isVoidAType(ftype.ret) ? "return null;" : "";
    // The type of a closure may contain type parameters of the enclosing function:
    // instantiate them with the current type bindings (if the enclosing function has them)
    ftypeCode = jg.accessType(ftype);
    if(!needs_no_cast && !translatingKwpDefaults && !isEmpty(getTypeParameters(ftype)) && /muTypeParameterMap(_) := jg.getFunction().body){
        ftypeCode = "<ftypeCode>.instantiate($typeBindings)";
    }
    res = "<funInstance>((<formals>) -\> { <reta><jg.getAccessor([uid])>(<ext_actuals>);<retb> }, <ftypeCode>)";
    return res;
}          
// ---- muOFun ----------------------------------------------------------------
       
JCode trans(muOFun(list[FUNID] funIds, AType ftype), JGenie jg){
    overloading = false;
    fname = jg.getAccessor(funIds);
   
    nformals = size(getFormals(ftype));
    sep = nformals > 0 ? "," : "";
    uniq = abs(uuidi());
    
    formals = ["$<uniq>_<i>" | i <- [0..nformals]];
    actualsWithCast = ["(<atype2javatype(getFormals(ftype)[i])>)<formals[i]>" | int i <- index(formals)];
    
    fun_kwFormals = [];
    set[MuExp] allExternalRefs = {};
    for(funId <- funIds){
        if(muFunctions[funId]?){
            fun = muFunctions[funId];
            fun_kwFormals += fun.ftype.kwFormals;
            allExternalRefs += { ev | ev <- fun.externalRefs, ev.pos? ? ev.pos >= 0 : true, ev notin fun.formals };
        }
    }
    // Pass the shared ValueRef itself (not a copy), so that assignments by the inner function are visible
    // in the enclosing function, as for direct calls (see muOCall)
    ext_actuals = [];
    if(!isEmpty(allExternalRefs)){
        loc scopeIn = muFunctions[[funId | funId <- funIds, muFunctions[funId]?][0]].scopeIn;
        ext_actuals = [getExternalAsArg(v, scopeIn, jg) | v <- sort(allExternalRefs)];
    }
    
    if(!isEmpty(fun_kwFormals)){
        // actualsWithCast += ["$kwpActuals"];
        actualsWithCast += ["Util.kwpMap()"];
    }
    actualsWithCast += ext_actuals;
    
    funInstance = "new TypedFunctionInstance<nformals>\<<"IValue"><sep><intercalate(",", ["IValue" | int _ <- [0 ..nformals]])>\>";
    
    formalsAsStr = intercalate(", ", formals);
    actualsWithCastAsStr = intercalate(", ", actualsWithCast);
    res =  "<funInstance>((<formalsAsStr>) -\> { return <fname>(<actualsWithCastAsStr>); }, <jg.accessType(ftype)>)";
    return res;
}

// ---- muComposedFun ---------------------------------------------------------

str trans(muComposedFun(MuExp left, MuExp right, AType leftType, AType rightType, AType resultType), JGenie jg){

    if(overloadedAType(rel[loc, IdRole, AType] overloads) := leftType){
        leftType = lubList(toList(overloads<2>));
    }
    
    if(overloadedAType(rel[loc, IdRole, AType] overloads) := rightType){
        rightType = lubList(toList(overloads<2>));
    }
 
    nformals = size(getFormals(rightType));
    sep = nformals > 0 ? "," : "";
    uniq = abs(uuidi());
    
    funInstance = "new TypedFunctionInstance<nformals>\<<"IValue"><sep><intercalate(",", ["IValue" | _ <- getFormals(rightType)])>\>";
    formals = intercalate(", ", ["$<uniq>_<i>" | i <- [0..nformals]]);
    formalsWithCast = intercalate(", ", ["(<atype2javatype(getFormals(rightType)[i])>)$<uniq>_<i>" | i <- [0..nformals]]);
    rightCall = "<trans(right, jg)>";
     
    rightCall = "<trans(right, jg)>.typedCall(<formalsWithCast>)";
    body = "return <trans(left, jg)>.typedCall(<rightCall>);";
    resultFunType = rightType[ret = leftType.ret];
    
    return "<funInstance>((<formals>) -\> { <body> }, <jg.accessType(resultFunType)>)";
}

// ---- muConstr --------------------------------------------------------------

str trans(muConstr(AType ctype), JGenie jg){
    if(overloadedAType(rel[loc, IdRole, AType] overloads) := ctype){
        ovl = [ atype | <loc l, constructorId(), AType atype> <- overloads ];
        if(size(ovl) != 1) throw "muConstr: overloaded constructor type: <ovl>";
        ctype = ovl[0];
    }
    nformals = size(ctype.fields);
    sep = nformals > 0 ? "," : "";
    
    funInstance = "new TypedFunctionInstance<nformals>\<<"IValue"><sep><intercalate(",", ["IValue" | _ <- ctype.fields])>\>";
    
    pos_formals = ["$P<i>" | i <- [0..nformals]];
   ftype = afunc(ctype.adt, ctype.fields, ctype.kwFields);
    return "<funInstance>((<intercalate(", ", pos_formals)>) -\> { return <makeConstructorCall(ctype,  pos_formals, [], jg)>;}, <jg.accessType(ftype)> )";
}

// ---- Tree operations -------------------------------------------------------

str trans(muTreeAppl(MuExp p, MuExp argList, loc src), JGenie jg) {
  return "$RVF.appl(<trans(p, jg)>, <trans(argList, jg)>).asWithKeywordParameters().setParameter(\"src\", <jg.shareConstant(src)>)";
}

str trans(muTreeAppl(MuExp p, list[MuExp] args, loc src), JGenie jg) {
  return "$RVF.appl(<trans(p, jg)>, $RVF.list(<intercalate(",", [trans(a, jg) | a <- args])>)).asWithKeywordParameters().setParameter(\"src\", <jg.shareConstant(src)>)";
}  
str trans(muTreeChar(int ch), JGenie jg) 
  = "$RVF.character(<ch>)";  

str trans(muTreeGetProduction(MuExp t), JGenie jg) {
    return  "((org.rascalmpl.values.parsetrees.ITree) <trans(t,jg)>).getProduction()";
}

str trans(muTreeIsProductionEqual(MuExp tree, MuExp production), JGenie jg){
    return  "$isTreeProductionEqual(<trans(tree, jg)>, <trans(production, jg)>)";
}

str trans(muTreeGetArgs(MuExp t), JGenie jg) {
    return "((org.rascalmpl.values.parsetrees.ITree) <trans(t, jg)>).getArgs()";
}

str trans(muTreeUnparse(MuExp t), JGenie jg) = "$RVF.string(org.rascalmpl.values.parsetrees.TreeAdapter.yield(<trans(t, jg)>))";
str trans(muTreeUnparseToLowerCase(MuExp t), JGenie jg) = "$RVF.string(org.rascalmpl.values.parsetrees.TreeAdapter.yield(<trans(t, jg)>).toLowerCase())";

// ---- Type parameters ---------------------------------------------------------

str trans(muTypeParameterMap(set[AType] parameters), JGenie jg){
    return "HashMap\<io.usethesource.vallang.type.Type,io.usethesource.vallang.type.Type\> $typeBindings = new HashMap\<\>();\n";
        //    '//<for(p <- parameters){>
        //    '//$typeBindings.put(<jg.accessType(p)>, $TF.voidType());
        //    '//<}>";
}

str trans(c:muComposedFun(MuExp left, MuExp right, AType leftType, AType rightType, AType resultType), JGenie jg){
    throw "muComposedFun: <c>";
}

// Variables

// ---- muVar -----------------------------------------------------------------

str varName(muVar(str name, loc _, int pos, AType _, IdRole idRole), JGenie _jg){
    result = asJavaName(name);
    if (name[0] != "$" && (pos >= 0 || isWildCard(name))){
        result += "_<abs(pos)>";
    }
    return result;
}

str varName(muVarKwp(str name, loc _, AType _), JGenie _jg){
    return asJavaName(name);
}
        
JCode trans(var:muVar(str name, loc fuid, int pos, AType atype, IdRole idRole), JGenie jg){
    //println("muVar: fuid=<fuid>, functionName: <jg.getFunctionName()>, moduleName: <jg.getModuleName()>");
    return jg.isRef(var) ? "<varName(var, jg)>.getValue()" 
                         : ( pos >= 0 ? varName(var, jg)
                                      : "<fuid == jg.getFunction().funId ? "" : (fuid == jg.getModuleLoc()) ? "" : "<module2field(fuid)>."><varName(var, jg)>"
                         );
}

// ---- muTmpIValue -----------------------------------------------------------------

JCode trans(var: muTmpIValue(str name, loc fuid, AType atype), JGenie jg)
    = jg.isRef(var) ? "<name>.getValue()" : name;
    
JCode trans(var: muTmpNative(str name, loc fuid, NativeKind nkind), JGenie jg)
    = jg.isRef(var) ? "<name>.getValue()" : name;
  
// ---- muVarDecl --------------------------------------------------------------

JCode trans(muVarDecl(v: muVar(str name, loc fuid, int pos, AType atype, IdRole idRole)), JGenie jg){
    jtype = atype2javatype(atype);
    return jg.isRef(v) ? "ValueRef\<<jtype>\> <varName(v, jg)> = new ValueRef\<<jtype>\>();\n"
                       : "<jtype> <varName(v, jg)> = null;\n";  
}

JCode trans(muVarDecl(v: muTmpIValue(str name, loc fuid, AType atype)), JGenie jg){
    jtype = atype2javatype(atype);
    return jg.isRef(v) ? "ValueRef\<<jtype>\> <name> = new ValueRef\<<jtype>\>();\n"
                       : "<jtype> <name> = null;\n";
}

JCode trans(muVarDecl(var: muTmpNative(str name, loc fuid, NativeKind nkind)), JGenie jg){
    <base, ref> = native2ref[nkind];
    return jg.isRef(var) ? "<ref> <name> = null;\n"
                         : "<base> <name> = null;\n";
}
  
// ---- muVarInit --------------------------------------------------------------

bool isSameVarModuloRole(MuExp x, MuExp y)
    = muVar(str name, loc fuid, int pos, AType _, IdRole _) := y && x.name == name && x.fuid == fuid && x.pos == pos;

str parens(str code)
    = endsWith(code, ";\n") ? "(<code[0..-2]>)" : "(<code>)";

JCode trans(muVarInit(v: muVar(str name, loc fuid, int pos, AType atype, IdRole idRole), MuExp exp), JGenie jg){
    jtype = atype2javatype(atype);
    if(jtype == "void"){
        return "";
    } else if(exp == muNoValue()){
        return jg.isRef(v) ? "ValueRef\<<jtype>\> <varName(v, jg)> = new ValueRef\<<jtype>\>();\n"
                           : "<jtype> <varName(v, jg)> = null;\n";  
    } else if(isSameVarModuloRole(v, exp)) { 
        return "";
    } else {   
        return jg.isRef(v) ? "final ValueRef\<<jtype>\> <varName(v, jg)> = <newValueRef(name, atype, exp, jg)>;\n" //new ValueRef\<<jtype>\>(<transWithCast(atype,exp,jg)>);\n"
                            : "<jtype> <varName(v, jg)> = (<jtype>)<transWithCast(atype, exp, jg)>;\n";  
    }
}

JCode trans(muVarInit(v: muTmpIValue(str name, loc fuid, AType atype), MuExp exp), JGenie jg){
    jtype = atype2javatype(atype);
    return jg.isRef(v) ? "final ValueRef\<<jtype>\> <name> = <newValueRef(name, atype, exp, jg)>;\n" //new ValueRef\<<jtype>\>(<transWithCast(atype,exp,jg)>);\n"
                       : "<jtype> <name> = (<jtype>)<parens(trans(exp, jg))>;\n";
}

map[NativeKind, tuple[str,str]] native2ref =
    (nativeInt()            : <"int", "IntRef">,
     nativeBool()           : <"boolean", "BoolRef">,
     nativeListWriter()     : <"IListWriter", "IListWriterRef">,
     nativeSetWriter()      : <"ISetWriter", "ISetWriterRef">,
     nativeMapWriter()      : <"IMapWriter", "IMapWriterRef">,
     nativeMatcher()        : <"Matcher", "MatcherRef">,
     nativeStrWriter()      : <"StringWriter", "StringWriterRef">,
     nativeDescendantIterator()
                            : <"DescendantMatchIterator", "DescendantMatchIteratorRef">,
     nativeTemplate()       : <"Template", "TemplateRef">,
     nativeException()      : <"Exception", "ExceptionRef">,
     nativeGuardedIValue()  : <"GuardedIValue", "GuardedIValueRef">,
     nativeITree()          : <"ITree", "ITreeRef">
     );

JCode trans(muVarInit(var: muTmpNative(str name, loc fuid, NativeKind nkind), MuExp exp), JGenie jg){
    rhs = muCon(value v) := exp ? "<v>" : trans(exp, jg);   // TODO does not work for all constants, e.g. datetime
    if(nkind == nativeGuardedIValue() && !producesNativeGuardedIValue(exp)){
        rhs = "new GuardedIValue(<rhs>)";
    }
    <base, ref> = native2ref[nkind];
    return jg.isRef(var) ? "final <ref> <name> = new <ref>(<rhs>);\n"
                         : "<base> <name> = <rhs>;\n";
}

// --- muConInit --------------------------------------------------------------

 JCode trans(muConInit(v:muVar(str name, loc fuid, int pos, AType atype, IdRole idRole), MuExp exp), JGenie jg){
    if(isSameVarModuloRole(v, exp)){
        return "";
    }
    lubType = alub(atype, getType(exp));
    jtype = atype2javatype(lubType);
    if(jg.isRef(v)){  
        return "final ValueRef\<<jtype>\> <varName(v, jg)> = <newValueRef(name, lubType, exp, jg)>;\n"; //new ValueRef\<<jtype>\>(<transWithCast(atype,exp,jg)>);\n";
    }
    return "<jtype> <varName(v, jg)> = (<jtype>)<transWithCast(atype, exp, jg)>;\n";
}
    
JCode trans(muConInit(v:muTmpIValue(str name, loc fuid, AType atype), MuExp exp), JGenie jg){
    jtype = atype2javatype(atype);
    return jg.isRef(v) ? "final ValueRef\<<jtype>\> <varName(v,jg)> = <newValueRef(name, atype, exp, jg)>;\n" //new ValueRef\<<jtype>\>(<transWithCast(atype,exp,jg)>);\n"
                       : "final <jtype> <name> = <transWithCast(atype, exp, jg)>;\n";
}

JCode trans(muConInit(var:muTmpNative(str name, loc fuid, NativeKind nkind), MuExp exp), JGenie jg){
    rhs = muCon(value v) := exp ? "<v>" : trans(exp, jg);
    <base, ref> = native2ref[nkind];
    return jg.isRef(var) ? "final <ref> <varName(var, jg)> = new <ref>(<rhs>);\n"
                         : "final <base> <name> = (<base>)<rhs>;\n";
}

str transWithCast(AType atype, con:muCon(c), JGenie jg) = trans(con, jg);

str transWithCast(AType atype1, v:muVar(str name, loc fuid, int pos, AType atype2, IdRole idRole), JGenie jg){
    return jg.isRef(v) ? trans(v, jg) : /*(equivalent(atype1, atype2) ? trans(v,jg) :*/ "((<atype2javatype(atype1)>)<trans(v,jg)>)";
}

str transWithCast(AType atype, kwp:muKwpActuals(_), JGenie jg) = trans(kwp, jg);

default str transWithCast(AType atype, MuExp exp, JGenie jg) {
    code = trans(exp, jg);
    if(producesNativeBool(exp)){
        return "$RVF.bool(<code>)";
    }
    if(producesNativeInt(exp)){
        return "$RVF.integer(<code>)";
    }
    if(producesNativeStr(exp)){
        return "$RVF.string(<code>)";
    }
    
    if(producesFunctionInstance(code)){
        return code;
    }
      
    expType = getType(exp);
    isequivalent = false;
    try {
         isequivalent = equivalent(expType,atype) && isEmpty(collectRascalTypeParams(expType));
    } catch _ : /* ignore failure */;
    
    //return isequivalent ? code : "((<atype2javatype(atype)>)<parens(code)>)";
    return "((<atype2javatype(atype)>)<parens(code)>)";
}

bool producesFunctionInstance(str code)
    = startsWith(code, "new TypedFunctionInstance");

// ---- muAssign --------------------------------------------------------------

JCode trans(muAssign(v:muVar(str name, loc fuid, int pos, AType atype, IdRole idRole), MuExp exp), JGenie jg){
    if(jg.isRef(v)){
        if(muPrim(op1, assignable_type, argtypes:[assignable_type, rhs_type],  [v, rhs], src) := exp, muCon(_) !:= rhs){
            // Case x += exp, where x is an external variable. Ensure proper execution order by executing exp first.
            naux += 1;
            aux = "$aux_<naux>";
            rhs_code = transPrim(op1, assignable_type, argtypes, ["<varName(v, jg)>.getValue()", aux], jg);
            return "<atype2javatype(rhs_type)> <aux> = <transWithCast(rhs_type, rhs, jg)>;
                   '<varName(v, jg)>.setValue(<rhs_code>);\n";
        }
        return "<varName(v, jg)>.setValue(<transWithCast(atype, exp, jg)>);\n";
    } else {
        return "<varName(v, jg)> = <transWithCast(atype, exp, jg)>;\n";
    }
}
    
JCode trans(muAssign(v:muTmpIValue(str name, loc fuid, AType atype), MuExp exp), JGenie jg){
    return jg.isRef(v) ? "<name>.setValue(<trans(exp, jg)>);\n"
                  : "<name> = <transWithCast(atype, exp, jg)>;\n";
}
JCode trans(muAssign(v:muTmpNative(str name, loc fuid, NativeKind nkind), MuExp exp), JGenie jg)
    = jg.isRef(v) ? "<name>.setValue(<trans2Native(exp, nkind, jg)>);\n"
                  : "<name> = <trans2Native(exp, nkind, jg)>;\n";

// muGetAnno
JCode trans(muGetAnno(MuExp exp, AType resultType, str annoName), JGenie jg){
    return "$annotation_get(((INode)<trans(exp, jg)>),\"<annoName>\")";
}
//TODO: the "_resultType" (instead of "resultType") is essential to
// avoid a hash collision, size of hash keys should increased!

// muGuardedGetAnno
JCode trans(muGuardedGetAnno(MuExp exp, AType _resultType, str annoName), JGenie jg){
   return "$guarded_annotation_get(((INode)<trans(exp, jg)>),\"<annoName>\")";
}    

// ---- muOCall --------------------------------------------------------------

list[JCode] getActuals(list[AType] argTypes, list[MuExp] largs, JGenie jg) {
    res = [ i < size(argTypes) ? transWithCast(argTypes[i], largs[i], jg) : trans(largs[i], jg) | i <- index(largs) ];
    return res;
}
    
JCode getKwpActuals(list[Keyword] kwFormals, lrel[str name, MuExp exp] kwpActuals, JGenie jg, bool isConstructor = false){ 
    if(isEmpty(kwpActuals)) return "Util.kwpMap()";
    
    kwpActualsCode = intercalate(", ",  [ *["\"<unescape(key)>\"", trans(exp, jg)] | <str key,  MuExp exp> <- kwpActuals]);
    return "Util.kwpMap(<kwpActualsCode>)";
}

tuple[list[JCode], list[JCode]] getPositionalAndKeywordActuals(funType:afunc(AType ret, list[AType] formals, list[Keyword] kwFormals, varArgs=varArgs), list[MuExp] actuals, lrel[str name, MuExp exp] kwpActuals, JGenie jg){
    resulting_actuals = [];
    if(varArgs){
        n = size(formals) - 1;
        resulting_actuals = getActuals(formals[0..n], actuals[0..n], jg);
        varElemType = getElementType(funType.formals[-1]);
        vargs = [ trans(e, jg) | e <- actuals[n .. ] ];
        if(isEmpty(vargs)){
            resulting_actuals += "$RVF.list()";
        } else {
            lastArgIsList = size(actuals) == size(formals) && isListAType(getType(actuals[-1]));
            resulting_actuals += lastArgIsList ? vargs : "$RVF.list(<intercalate(",", vargs)>)";
        }
    } else {
        resulting_actuals = getActuals(formals, actuals, jg);
    }
   
    if(isEmpty(kwFormals)){
        return <resulting_actuals, []>;
    } else {
        return <resulting_actuals, [getKwpActuals(kwFormals, kwpActuals, jg)]>;
    }
}

tuple[list[JCode], list[JCode]] getPositionalAndKeywordActuals(consType:acons(AType adt, list[AType] fields, list[Keyword] kwFields), list[MuExp] actuals, lrel[str name, MuExp exp] kwpActuals, JGenie jg){
    resulting_actuals = getActuals(fields, actuals, jg);
    
    if(isEmpty(consType.kwFields) && !jg.hasCommonKeywordFields(consType)){
       return <resulting_actuals, []>;
    } else {
       return <resulting_actuals, [getKwpActuals(kwFields, kwpActuals, jg, isConstructor=true)]>;
    }
}

// An overloaded type: the function is called via its resolver, therefore handle the actuals in the same way as for a muOFun
tuple[list[JCode], list[JCode]] getPositionalAndKeywordActuals(ovlType:overloadedAType(rel[loc, IdRole, AType] _), list[MuExp] actuals, lrel[str name, MuExp exp] kwpActuals, JGenie jg){
    resulting_actuals = getActuals(getFunctionOrConstructorArgumentTypes(ovlType), actuals, jg);

    if(hasKeywordParameters(ovlType)){
        return <resulting_actuals, [getKwpActuals(getFunctionOrConstructorKeywords(ovlType), kwpActuals, jg)]>;
    } else {
        return <resulting_actuals, []>;
    }
}

JCode trans(muOCall(MuExp fun, AType ftype, list[MuExp] largs, lrel[str kwpName, MuExp exp] kwargs, src), JGenie jg){
    // println("muOCall((<fun>, <ftype>, ..., <src>");
    argTypes =    getFunctionOrConstructorArgumentTypes(ftype);
    actuals = getActuals(argTypes, largs, jg);
    cst = (getResult(ftype) == avoid()) ? "" : "(<atype2javatype(getResult(ftype))>)";
    if(muOFun(list[FUNID] funIds, AType _) := fun){   
        kwactuals = hasKeywordParameters(ftype) ? getKwpActuals(ftype has kwFields ? ftype.kwFields : getFunctionOrConstructorKeywords(ftype), kwargs, jg) : [];
        isInnerFunction = any( funId <- funIds, muFunctions[funId]?, !isGlobalScope(muFunctions[funId].scopeIn) );
        externals = [];
        if(isInnerFunction){
            externalRefs = { *jg.getExternalRefs(funId) | funId <- funIds };
            loc scopeIn = muFunctions[funIds[0]].scopeIn;
            externals = [ getExternalAsArg(var, scopeIn, jg) | var <- sort(externalRefs)];
        }
        return "<jg.getAccessor(funIds)>(<intercalate(", ", actuals + kwactuals + externals)>)";
    }
    
    if(muFun(loc uid, _) := fun){
        <actuals, kwactuals> = getPositionalAndKeywordActuals(ftype, largs, kwargs, jg);
        externalRefs = jg.getExternalRefs(uid);
        currentScope = jg.getFunction().funId;
        externals = [ getExternalAsArg(var, currentScope, jg) | var <- sort(externalRefs)];   
        if(jg.isContainedIn(uid, jg.getModuleLoc())){
            fn = muFunctions[uid];
            arg_list = "(<intercalate(", ", actuals + kwactuals + externals)>)"; 

            fun_name = isGlobalScope(fn.scopeIn) 
                            ? (isMainName(fn.name) ? fn.name : "$me.<asJavaName(getFunctionName(fn))>")
                            : (isClosureName(fn.name) 
                                    ? fn.name 
                                    : jg.getFunctionNameInContext(fn.scopeIn, fn.name) + jg.getInnerFunctionSuffix(uid)
                              );           

            result = "<asJavaName(fun_name)><arg_list>";
            
            return result;
       } else {
            return "<jg.getAccessor([uid])>(<intercalate(", ", actuals + kwactuals + externals)>)";
       }
    }
    
    if(muConstr(AType ctype) := fun){
        <actuals, kwactuals> = getPositionalAndKeywordActuals(ctype, largs, kwargs, jg);
        return makeConstructorCall(ctype, actuals, kwactuals, jg);        
    }
    
    if(muComposedFun(MuExp left, MuExp right, AType _, AType _, AType resultType) := fun){
        rightCall = "<trans(right, jg)>.typedCall(<intercalate(", ", actuals)>)";
        cst = "(<atype2javatype(resultType)>)";
        return "(<cst><trans(left, jg)>).typedCall(<rightCall>)";
    }
    cst ="(<atype2javatype(ftype)>)";
    fun_code = trans(fun, jg);
    typed_call = ".typedCall(<intercalate(", ", actuals)>)";
    call_code = isEmpty(cst) ? "<fun_code><typed_call>" : "(<cst><fun_code>)<typed_call>";
    
    return call_code;
}

JCode trans(muReturnFirstSucceeds(list[str] formals, list[MuExp] exps), JGenie jg){
    return 
    "<for(exp <- exps){>
    'try {
    '   <trans(exp, jg)>
    '} catch (Throw e) {
    '   if(!((IConstructor)e.getException()).getName().equals(\"CallFailed\")) throw e;
    '}<}>
    'throw RuntimeExceptionFactory.callFailed($RVF.list(<intercalate(", ", formals)>));
    ";
}

// ---- muGetKwField ------------------------------------------------------

str prefix(str moduleName, JGenie jg){
    mn = jg.getModuleName();
    res = (isEmpty(moduleName) || moduleName == jg.getModuleName()) ? "" : (module2field(moduleName) + ".");
    return res;
}

JCode trans(muGetKwField(AType resultType,  adtType:aadt(_,_,_), MuExp cons, str fieldName, str moduleName), JGenie jg){
    adtName = isEmpty(adtType.parameters) ? adtType.adtName : "<adtType.adtName>_<size(adtType.parameters)>";
    if(asubtype(adtType, treeType)){
        adtName = "Tree";
    }
    return "<prefix(moduleName,jg)>$getkw_<adtName>_<asJavaName(fieldName,completeId=false)>(<transWithCast(adtType, cons, jg)>)";
}

JCode trans(muGetKwField(AType resultType,  consType:acons(AType adt, list[AType] fields, list[Keyword] kwFields), MuExp cons, str fieldName, str moduleName), JGenie jg){
    adtName = getUniqueADTName(adt);
    if(asubtype(adt, treeType)){
        adtName = "Tree";
    }
    isConsKwField = fieldName in {kwf.fieldType.alabel | kwf <- kwFields};
    return isConsKwField ? "<prefix(moduleName,jg)>$getkw_<adtName>_<asJavaName(consType.alabel,completeId=false)>_<asJavaName(fieldName,completeId=false)>(<transWithCast(consType, cons, jg)>)"
                         : "<prefix(moduleName,jg)>$getkw_<adtName>_<asJavaName(fieldName,completeId=false)>(<transWithCast(consType, cons, jg)>)";
}

JCode trans(muGetKwField(AType resultType,  aparameter(_, atp), MuExp cons, str fieldName, str moduleName), JGenie jg){
    return trans(muGetKwField(resultType,  atp, cons, fieldName, moduleName), jg);
}

// For a start[X] value use the keyword field getter of Tree
JCode trans(muGetKwField(AType resultType,  startType:\start(_, _), MuExp cons, str fieldName, str moduleName), JGenie jg)
    = "<prefix(moduleName,jg)>$getkw_Tree_<asJavaName(fieldName,completeId=false)>(<transWithCast(startType, cons, jg)>)";

// ---- muGetField ---------------------------------------------------------

JCode trans(muGetField(AType resultType, AType consType, MuExp cons, str fieldName), JGenie jg)
    = transMuGetField(resultType, consType, cons, fieldName, jg);
    
JCode transMuGetField(AType resultType, aloc(), MuExp exp, str fieldName, JGenie jg)
    = castArg(resultType, "$aloc_get_field(<transWithCast(aloc(),exp,jg)>, \"<fieldName>\")");

JCode transMuGetField(AType resultType, adatetime(), MuExp exp, str fieldName, JGenie jg)
    = castArg(resultType, "$adatetime_get_field(<transWithCast(adatetime(),exp,jg)>, \"<fieldName>\")");
 
JCode transMuGetField(AType resultType, anode(_), MuExp exp, str fieldName, JGenie jg)
    = castArg(resultType, "$anode_get_field(<transWithCast(anode([]),exp,jg)>, \"<unescape(fieldName)>\")");
    
JCode transMuGetField(AType resultType, tup:atuple(_), MuExp exp, str fieldName, JGenie jg){
    n = getTupleFieldIndex(tup, fieldName);
    return castArg(resultType, "$atuple_get_field_by_index(<transWithCast(tup,exp,jg)>, <n>)");
}
  
JCode transMuGetField(AType resultType, areified(AType atype), MuExp exp, str fieldName, JGenie jg)
    = castArg(resultType, "$areified_get_field(<trans(exp,jg)>, \"<unescape(fieldName)>\")");
          
default JCode transMuGetField(AType resultType, AType consType, MuExp cons, str fieldName, JGenie jg){
    if(overloadedAType(rel[loc, IdRole, AType] overloads) := consType){
        ovl = [ atype | <loc l, constructorId(), AType atype> <- overloads, hasField(atype, fieldName) ];
        if(size(ovl) != 1) throw "muGetField: overloaded constructor type: <ovl>";
        consType = ovl[0];
    }
    qFieldName = "\"<fieldName>\"";
    
    if(isNonTerminalAType(consType)){
        //return castArg(resultType, "org.rascalmpl.values.parsetrees.TreeAdapter.getLabeledField((org.rascalmpl.values.parsetrees.ITree) <trans(cons, jg)>, <qFieldName>).tree");
        return castArg(resultType,  "$aadt_get_field(<transWithCast(consType, cons, jg)>, <qFieldName>)");
    } else if(isIterType(consType)){
        //return castArg(resultType,  "$aadt_get_field(<trans(cons, jg)>, <qFieldName>)");
        return castArg(resultType, "org.rascalmpl.values.parsetrees.TreeAdapter.getLabeledField((org.rascalmpl.values.parsetrees.ITree) <trans(cons, jg)>, <qFieldName>).tree");
    } else if(isTerminalType(consType)){
        return castArg(resultType,  "$aadt_get_field(<transWithCast(consType, cons, jg)>, <qFieldName>)");
        //return castArg(resultType, "org.rascalmpl.values.parsetrees.TreeAdapter.getLabeledField((org.rascalmpl.values.parsetrees.ITree) <trans(cons, jg)>, <qFieldName>).tree");
       
   } else if(isRegExpType(consType)){
        return castArg(resultType,  "$aadt_get_field(<transWithCast(consType, cons, jg)>, <qFieldName>)");
        //return castArg(resultType, "org.rascalmpl.values.parsetrees.TreeAdapter.getLabeledField((org.rascalmpl.values.parsetrees.ITree) <trans(cons, jg)>, <qFieldName>).tree");
    } else 
    if(isConstructorAType(consType) || isADTAType(consType)){
        return castArg(resultType, "$aadt_get_field(<transWithCast(consType, cons, jg)>, <qFieldName>)");
    } else {
        throw muGetField(resultType, consType, cons, fieldName);
    }
}
 
 // ---- muGuardedGetField -------------------------------------------------
 
 JCode trans(muGuardedGetField(AType resultType, AType consType, MuExp cons, str fieldName), JGenie jg)
    = transMuGuardedGetField(resultType, consType, cons, fieldName, jg);
    
 JCode transMuGuardedGetField(AType resultType, al:aloc(), MuExp exp, str fieldName, JGenie jg)
    = "$guarded_aloc_get_field(<transWithCast(al,exp,jg)>, \"<fieldName>\")";

JCode transMuGuardedGetField(AType resultType, ad:adatetime(), MuExp exp, str fieldName, JGenie jg)
    = "$guarded_adatetime_get_field(<transWithCast(ad, exp,jg)>, \"<fieldName>\")";
    
JCode transMuGuardedGetField(AType resultType, an:anode(_), MuExp exp, str fieldName, JGenie jg)
    = "$guarded_anode_get_field(<transWithCast(an, exp, jg)>, \"<unescape(fieldName)>\")";
    
JCode transMuGuardedGetField(AType resultType, at:atuple(_), MuExp exp, str fieldName, JGenie jg)
    = "$guarded_atuple_get_field(<transWithCast(at, exp,jg)>, \"<unescape(fieldName)>\")";

JCode transMuGuardedGetField(AType resultType, adtType: aadt(str adtName, list[AType] parameters, SyntaxRole syntaxRole), MuExp exp, str fieldName, JGenie jg)
    = "$guarded_aadt_get_field(<transWithCast(adtType, exp,jg)>,  \"<unescape(fieldName)>\")";
 
default JCode transMuGuardedGetField(AType resultType, consType:acons(AType adt, list[AType] fields, list[Keyword] kwFields), MuExp cons, str fieldName, JGenie jg){
    base = transWithCast(consType, cons, jg);
    qFieldName = "\"<unescape(fieldName)>\"";
    for(field <- fields){
        if(fieldName == field.alabel){
        
            return "((<atype2javatype(field)>)<base>.get(<qFieldName>))";
        }
    }
    throw "muGuardedGetField <resultType>, <consType>, <fieldName>";
 }
// ---- muGuardedGetKwField -------------------------------------------------

JCode trans(muGuardedGetKwField(AType resultType, aadt(str adtName, list[AType] parameters, SyntaxRole syntaxRole), MuExp exp, str fieldName, str moduleName), JGenie jg)
    = "$guarded_aadt_get_field(<trans(exp,jg)>,  \"<unescape(fieldName)>\")";

// Handle start[X]
JCode trans(muGuardedGetKwField(AType resultType, \start(_, _), MuExp exp, str fieldName, str moduleName), JGenie jg)
    = "$guarded_aadt_get_field(<trans(exp,jg)>,  \"<unescape(fieldName)>\")";

// ---- muSetField ------------------------------------------------------------

JCode trans(muSetField(AType resultType, AType baseType, MuExp baseExp, value fieldName, MuExp repl), JGenie jg){
    return transMuSetField(resultType, baseType, baseExp, fieldName, repl, jg);
}
JCode transMuSetField(AType resultType, aloc(), MuExp baseExp, str fieldName, MuExp repl, JGenie jg)
    = "$aloc_field_update(\"<fieldName>\", <trans(repl, jg)>, <transWithCast(aloc(), baseExp, jg)>)";

JCode transMuSetField(AType resultType, adatetime(), MuExp baseExp, str fieldName, MuExp repl, JGenie jg)
    = "$adatetime_field_update(\"<fieldName>\", <trans(repl, jg)>, <transWithCast(adatetime(), baseExp, jg)>)";
    
JCode transMuSetField(AType resultType, anode(_), MuExp baseExp, str fieldName, MuExp repl, JGenie jg)
    = "$anode_field_update(\"<unescape(fieldName)>\", <trans(repl, jg)>, <transWithCast(anode([]), baseExp, jg)>)";    

JCode transMuSetField(AType resultType, AType baseType, MuExp baseExp, int fieldIdentity, MuExp repl, JGenie jg)
    = "$atuple_update(<fieldIdentity>,  <trans(repl, jg)>, <trans(baseExp, jg)>)" when isTupleAType(baseType);
 
JCode transMuSetField(AType resultType, a:aadt(str adtName, list[AType] parameters, SyntaxRole syntaxRole), MuExp baseExp, str fieldName, MuExp repl, JGenie jg)
    = castArg(a, "$aadt_field_update(\"<unescape(fieldName)>\", <trans(repl, jg)>, <transWithCast(a, baseExp,jg)>)");

default JCode transMuSetField(AType resultType, AType baseType, MuExp baseExp, str fieldName, MuExp repl, JGenie jg){
    return asubtype(baseType, treeType) ? castArg(baseType, "$aadt_field_update(\"<unescape(fieldName)>\", <trans(repl, jg)>, (IConstructor)<trans(baseExp,jg)>)")
                                        : "<transWithCast(baseType, baseExp, jg)>.set(\"<unescape(fieldName)>\", <trans(repl, jg)>)"; /* order? */
}      

// ---- muPrim -----------------------------------------------------------

JCode trans(muPrim(str name, AType result, list[AType] details, list[MuExp] exps, loc src), JGenie jg){
    //details = [ overloadedAType(rel[loc, IdRole, AType] overloads) := d ? lubList(toList(overloads<2>)) : d | d <- details];
    actuals = transPrimArgs(name, result, details, exps, jg);
    try {
        return transPrim(name, result, details, actuals, jg);
    } catch e: {
        throw "muPrim fails for <src>: <e>";
    }
}

JCode trans(muCallJava(str name, str class, AType funType, list[MuExp] largs, FUNID enclosingFun), JGenie jg){
    jg.addImportedLibrary(class);
  
    actuals = [ trans(arg, jg) | arg <- largs ];
    
    if(!isEmpty(funType.kwFormals)){
        kwpActuals = "$kwpActuals"; 
        for(kwFormal <- funType.kwFormals){
            escapedKwName = unescape(kwFormal.fieldType.alabel);
            actuals += "(<atype2javatype(kwFormal.fieldType)>)(<kwpActuals>.containsKey(\"<escapedKwName>\") ? <kwpActuals>.get(\"<escapedKwName>\") : $kwpDefaults.get(\"<escapedKwName>\"))";
        }
    }
    
    code = "<asBaseClassName(class)>.<name>(<intercalate(", ", actuals)>)";
    return funType.ret == avoid() ? code : "(<atype2javatype(funType.ret)>)<code>";
}

// ---- muReturn0 -------------------------------------------------------------

JCode trans(muReturn0(), JGenie jg){
    return "return;";
}

JCode trans(muReturn0FromVisit(), JGenie jg)
    = "$traversalState.setLeavingVisit(true);
      'return;\n";

str semi(str code){
    if(/\)$/ := code) return "<code>;" ;
    if(/[;}][\ \t]*(\/\/.*$)?[\ \t \n]*/ := code) return code;
    if(/\/\*.*\*\// := code) return code;
    return "<code>;";
    
    
    //return /\)$/ := code ? "<code>;" 
    //                     : /[;}][\ \t]*(\/\/.*$)?[\ \t \n]*/ := code ? code 
    //                                                                 : "<code>;";
}

str semi_nl(str code)
    = "<semi(code)>\n";
 
JCode trans2Void(MuExp exp, JGenie jg)
   = "/* void:  <exp> */"
   when getName(exp) in {"muCon", "muVar", "muTmp"};

JCode trans2Void(MuExp exp, JGenie jg)
   =  semi_nl(trans(exp, jg))
   when getName(exp) in {"muOCall", "muCallJava", "muReturn0", "muReturn1"};
   
// Expressions that only produce a value (and may throw, e.g., NoSuchField) but whose translation is
// not a valid Java statement (e.g., it is wrapped in a cast).
JCode trans2Void(MuExp exp, JGenie jg)
   = "{ final Object $discarded = <trans(exp, jg)>; }\n"
   when getName(exp) in {"muGetField", "muGuardedGetField", "muGetKwField", "muGuardedGetKwField",
                         "muGetFieldFromConstructor", "muGetKwFieldFromConstructor", "muGetKwp",
                         "muGetAnno", "muSetField", "muSubscript"};

JCode trans2Void(muBlock(list[MuExp] exps), JGenie jg)
    = "<for(exp <- exps){><trans2Void(exp, jg)><}>";
    
JCode trans2Void(muValueBlock(AType t, list[MuExp] exps), JGenie jg)
    = "<for(exp <- exps){><trans2Void(exp, jg)><}>";

//JCode trans2Void(muIfExp(MuExp cond, muBlock([]), MuExp elsePart), JGenie jg)
//   = "if(!<trans2NativeBool(cond, jg)>){
//     '  <trans2Void(elsePart, jg)>
//     '}\n";

JCode trans2Void(muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart), JGenie jg)
   = (thenPart == muBlock([])) 
     ?  "if(!<trans2NativeBool(cond, jg)>){
        '  <trans2Void(elsePart, jg)>
        '}\n"
     : ((elsePart == muBlock([])) 
         ? "if(<trans2NativeBool(cond, jg)>){
           '  <trans2Void(thenPart, jg)>
           '}\n"
         : "if(<trans2NativeBool(cond, jg)>){
           '  <trans2Void(thenPart, jg)>
           '} else {
           '  <trans2Void(elsePart, jg)>
           '}\n");
 
default JCode trans2Void(MuExp exp, JGenie jg){
    return semi(trans(exp, jg));
}  

// ---- muNot -----------------------------------------------------------------

JCode trans(muNot(MuExp exp), JGenie jg){
    actuals = transPrimArgs("not", abool(), [abool()], [exp], jg);
    return transPrim("not", abool(), [abool()], actuals, jg);
} 
// ---- muReturn1 -------------------------------------------------------------

JCode trans2IValue(MuExp exp, JGenie jg){
    if(producesNativeBool(exp))
        return trans2IBool(exp, jg);
    if(producesNativeInt(exp))
        return trans2IInteger(exp, jg);
    return trans(exp, jg);
}

JCode trans(r: muReturn1(AType t, muBlock([])), JGenie jg){
    return "/*<r>*/"; //"return null;";
}

JCode trans(muReturn1(AType result, MuExp exp), JGenie jg)
    = transMuReturn1(result, exp, jg);

JCode transMuReturn1(AType result, v:muVisit(_,_,_,_,_), JGenie jg)
    = "IValue $visitResult = <trans(v, jg)>;
      'return (<atype2javatype(result)>)$visitResult;";

default JCode transMuReturn1(AType result, MuExp exp, JGenie jg){
    if(result == avoid()){
        return "<trans(exp, jg)>; 
               'return;\n";
    }
    return "return <transWithCast(result, exp, jg)>;";
}

JCode trans(muReturn1FromVisit(AType result, MuExp exp), JGenie jg)
    = "$traversalState.setLeavingVisit(true);
      'return <transWithCast(result, exp, jg)>;\n";

JCode trans(muFilterReturn(), JGenie jg)    // Return for filter statement
    = "throw new Filtered()";             

// ---- muKwpActuals ----------------------------------------------------------

JCode trans(muKwpActuals(lrel[str name, MuExp exp] kwpActuals), JGenie jg){
     return "Util.kwpMap(<intercalate(", ",  [ *["\"<key>\"", trans(exp, jg)] | <str key,  MuExp exp> <- kwpActuals])>)";
   }

// ---- muKwpMap --------------------------------------------------------------

JCode trans(muKwpMap(lrel[str kwName, AType atype, MuExp defaultExp] kwpDefaults), JGenie jg){
    kwpActuals = "$kwpActuals"; 
    return "
           '    <kwpActuals>.isEmpty() ? $kwpDefaults
           '                           : Util.kwpMap(<for(<str key, AType atype, MuExp exp> <- kwpDefaults, muCon(_) !:= exp){>\"<key>\", <kwpActuals>.containsKey(\"<unescape(key)>\") ? ((<atype2javatype(atype)>) <kwpActuals>.get(\"<unescape(key)>\")) : <transWithCast(atype,exp,jg)>)<}>)";

}

// ---- muVarKwp --------------------------------------------------------------

JCode trans(var:muVarKwp(str name, loc fuid, AType atype),  JGenie jg){
    if(jg.getFunction().funId == fuid){
        return getVarKwp(var, jg);
    } else {
        return "((<atype2javatype(atype)>) <unescape(name)>.getValue())";
    }
}

// The keyword parameters of fun that are referred to by inner functions of fun (one per name)
set[MuExp] capturedKwps(MuFunction fun){
    captured = { var | MuFunction inner <- range(muFunctions), inner.funId != fun.funId, var:muVarKwp(_, fuid, _) <- inner.externalRefs, fuid == fun.funId };
    return { getOneFrom({ v | v <- captured, v.name == name }) | str name <- { v.name | v <- captured } };
}

// Is keyword parameter var (declared in fun) referred to by an inner function of fun?
bool isCapturedKwp(MuExp var, MuFunction fun)
    = var.fuid == fun.funId && any(v <- capturedKwps(fun), v.name == var.name);

// Lookup of a keyword parameter in the function that declares it
str kwpLookup(str name, AType atype)
    = "((<atype2javatype(atype)>) ($kwpActuals.containsKey(\"<unescape(name)>\") ? $kwpActuals.get(\"<unescape(name)>\") : $kwpDefaults.get(\"<unescape(name)>\")))";

JCode getVarKwp(var:muVarKwp(str name, loc fuid, AType atype),  JGenie jg){
    fun = jg.getFunction();
    if(var in fun.externalRefs){
        return varName(var);
    } else if(isCapturedKwp(var, fun) && !translatingKwpDefaults){
        // Note: the default of one keyword parameter may refer to another one; these defaults are computed
        // before the ValueRefs for captured keyword parameters are declared (and nothing can have assigned them yet)
        return "((<atype2javatype(atype)>) <varName(var, jg)>.getValue())";
    } else {
        return kwpLookup(name, atype);
    }
}

JCode getExternalAsArg(var:muVarKwp(str name, loc fuid, AType atype), loc scopeIn, JGenie jg){
    fun = jg.getFunction();
    if(var in fun.externalRefs || isCapturedKwp(var, fun)){
        return varName(var);
    } else {
        return newValueRef(name, atype2javatype(atype), kwpLookup(name, atype), jg);
    }
}

JCode getExternalAsArg(var:muVar(str name, loc fuid, int pos, AType atype, IdRole idRole), loc scopeIn, JGenie jg){
    if(jg.isContainedIn(scopeIn, var.fuid) && (jg.isRef(var) || var.idRole notin assignableRoles)){
        return "<asJavaName(var.name)>_<var.pos>";
    }
    return newValueRef(var.name, var.atype, var, jg);
}

JCode trans(muIsVarKwpDefined(muVarKwp(str name, loc fuid, AType atype)),  JGenie jg)
    = "$kwpActuals.containsKey(\"<unescape(name)>\")";
    
JCode trans(muAssign(var:muVarKwp(str name, loc fuid, AType atype), MuExp exp), JGenie jg){
    fun = jg.getFunction();
    if(fun.funId != fuid){
        return "<unescape(name)>.setValue(<trans(exp, jg)>);\n";
    }
    if(isCapturedKwp(var, fun)){
        // Shared with inner functions: update the ValueRef (and the actuals, for muIsVarKwpDefined)
        tmp = jg.newTmp("kwp");
        return "<atype2javatype(atype)> <tmp> = (<atype2javatype(atype)>)(<trans(exp, jg)>);
               '$kwpActuals.put(\"<unescape(name)>\", <tmp>);
               '<varName(var, jg)>.setValue(<tmp>);\n";
    }
    return "$kwpActuals.put(\"<unescape(name)>\", <trans(exp, jg)>);\n";
}

JCode trans(muIsKwpConstructorDefined(MuExp exp, str kwpName), JGenie jg)
    = "<trans(exp, jg)>.asWithKeywordParameters().hasParameter(\"<unescape(kwpName)>\")";

JCode trans(muHasKwp(MuExp exp, str kwName), JGenie jg)
    = "<trans(exp, jg)>.asWithKeywordParameters().hasParameter(\"<unescape(kwName)>\")";

JCode trans(muGetKwp(MuExp exp, AType atype, str kwpName, str moduleName), JGenie jg){
   getterAccessor = isEmpty(moduleName) ? jg.getATypeAccessor(atype) : prefix(moduleName, jg);
   if(acons(AType adtType, list[AType] _, list[Keyword] _) := atype){
        adtName = getUniqueADTName(adtType);
        return "<getterAccessor>$getkw_<adtName>_<asJavaName(kwpName,completeId=false)>(<transWithCast(adtType, exp, jg)>)";
   } else if(anode(_) := atype){
       return "<trans(exp, jg)>.asWithKeywordParameters().getParameter(\"<unescape(kwpName)>\")";
   } else if(a: aadt(str _, list[AType] _, SyntaxRole _) := atype){
       adtName = getUniqueADTName(a);
       return "<getterAccessor>$getkw_<adtName>_<asJavaName(kwpName,completeId=false)>(<transWithCast(a, exp, jg)>)";
   } else {
        return "((<atype2javatype(atype)>)<trans(exp, jg)>.asWithKeywordParameters().getParameter(\"<unescape(kwpName)>\"))";
   }
}
// ---- muGetKwFieldFromConstructor

JCode trans(muGetKwFieldFromConstructor(AType resultType, MuExp exp, str kwpName), JGenie jg)
    = "((<atype2javatype(resultType)>)<trans(exp, jg)>.asWithKeywordParameters().getParameter(\"<unescape(kwpName)>\"))";
 
// ---- muGetFieldFromConstructor

JCode trans(muGetFieldFromConstructor(AType resultType, AType consType, MuExp exp, str fieldName), JGenie jg){
    if(isSyntaxType(consType)){
        return "((<atype2javatype(resultType)>) org.rascalmpl.values.parsetrees.TreeAdapter.getLabeledField((ITree)<trans(exp, jg)>, \"<fieldName>\").tree)";
    } else {
        i = indexOf([fld.alabel | fld <- consType.fields], fieldName);
        return "((<atype2javatype(resultType)>)<trans(exp, jg)>.get(<i>))";
     }
 }

JCode trans(muInsert(AType atype, MuExp exp), JGenie jg)
    = "$traversalState.setMatchedAndChanged(true, true);
      'return <trans(exp, jg)>;\n";

// Assignment, If and While

JCode trans(muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart), JGenie jg)
    = "if(<trans2NativeBool(cond, jg)>){
      '   <trans2Void(thenPart, jg)>
      '} else {
      '   <trans2Void(elsePart, jg)>
      '}";

JCode trans(exp: muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart), JGenie jg)
    = transMuIfExp(exp, cond, thenPart, elsePart, jg);
    
JCode transMuIfExp(MuExp exp, MuExp cond, muBlock([]), MuExp elsePart, JGenie jg)
   = "if(!<trans2NativeBool(cond, jg)>){
     '  <trans2Void(elsePart, jg)>
     '}";
   
JCode transMuIfExp(MuExp exp, MuExp cond, MuExp thenPart, muBlock([]), JGenie jg)
   = "if(<trans2NativeBool(cond, jg)>){
     '  <trans2Void(thenPart, jg)>
     '}\n";

default JCode transMuIfExp(MuExp exp, MuExp cond, MuExp thenPart, MuExp elsePart, JGenie jg){
    if(!producesNativeBool(exp)){
      //if(producesNativeBool(thenPart)) transThen = trans2IValue;
      //if(producesNativeBool(elsePart)) transElse = trans2IValue;
      return "(<trans2NativeBool(cond, jg)> ? <trans2IValue(thenPart, jg)> : <trans2IValue(elsePart, jg)>)";
    }
    return "(<trans2NativeBool(cond, jg)> ? <trans(thenPart, jg)> : <trans(elsePart, jg)>)";
}

JCode trans(muIf(MuExp cond, MuExp thenPart), JGenie jg){
    tcond = trans2NativeBool(cond, jg);
    switch(tcond){
        case "true": return trans2Void(thenPart, jg);
        case "false": return "";
        default:
            return "if(<tcond>){
                   '   <trans2Void(thenPart, jg)>
                   '}\n";
    }
}

JCode trans(muWhileDo(str label, MuExp cond, MuExp body), JGenie jg){
    cond_code = trans2NativeBool(cond, jg);
    if(muExists(btscope, MuExp exp) := body){
       return
            "<isEmpty(label) ? "" : "<asJavaName(label)>:">
            '//<btscope>:
            '    while(<cond_code>){
            '    <btscope>: 
            '       do {
            '         <trans2Void(exp, jg)>
            '          //break <asJavaName(label)>; //muWhileDo
            '       } while(false);\n
            '    }\n";
    }
    return "<isEmpty(label) ? "" : "<asJavaName(label)>:">
           '    while(<cond_code>){
           '        <trans2Void(body, jg)>
           '    }\n";
}

JCode trans(muDoWhile(str label, MuExp body, MuExp cond), JGenie jg){
    return "<isEmpty(label) ? "" : "<asJavaName(label)>:">
           '    do{
           '        <trans2Void(body, jg)>
           '    } while(<trans2NativeBool(cond, jg)>);\n";
}

JCode trans(muForAll(str btscope, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont), JGenie jg){
    iterCode = (muPrim("subsets", _, _, _, _) := iterable ||  muDescendantMatchIterator(_,_) := iterable) ? trans(iterable, jg) : transWithCast(iterType, iterable, jg);

    if(isIterType(iterType)){
        iterCode = "org.rascalmpl.values.parsetrees.TreeAdapter.getArgs(<iterCode>)";
    }
    return
        (muDescendantMatchIterator(_,_) := iterable) ? 
            ("<isEmpty(btscope) ? "" : "<btscope>:">
             'for(IValue <var.name> : <iterCode>){
             '    <trans2Void(body, jg)>
             '}
             '<trans2Void(falseCont, jg)>
             ")
        :
            ("<isEmpty(btscope) ? "" : "<btscope>:">
            'for(IValue <var.name>_for : <iterCode>){
            '    <atype2javatype(var.atype)> <var.name> = (<atype2javatype(var.atype)>) <var.name>_for;
            '    <trans2Void(body, jg)>
            '}
            '<trans2Void(falseCont, jg)>
            ");
}

// JCode trans(muForAny(str btscope, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont), JGenie jg){
//     iterCode = (muPrim("subsets", _, _, _, _) := iterable ||  muDescendantMatchIterator(_,_) := iterable) ? trans(iterable, jg) : transWithCast(iterType, iterable, jg);

//     if(isIterType(iterType)){
//         iterCode = "org.rascalmpl.values.parsetrees.TreeAdapter.getArgs(<iterCode>)";
//     }
//     return
//         (muDescendantMatchIterator(_,_) := iterable) ? 
//             ("<isEmpty(btscope) ? "" : "<btscope>:">
//              'for(IValue <var.name> : <iterCode>){
//              '    <trans2Void(body, jg)>
//              '}
//              '<trans2Void(falseCont, jg)>
//              ")
//         :
//             ("<isEmpty(btscope) ? "" : "<btscope>:">
//             'for(IValue <var.name>_for : <iterCode>){
//             '    <atype2javatype(var.atype)> <var.name> = (<atype2javatype(var.atype)>) <var.name>_for;
//             '    <trans2Void(body, jg)>
//             '}
//             '<trans2Void(falseCont, jg)>
//             ");
// }

// muExists

JCode trans(muExists(btscope, MuExp exp), JGenie jg)
    = transMuExists(btscope, exp, jg);

JCode transMuExists(btscope, muFail(btscope), JGenie jg)
    = "/*muExists <muExists(btscope, muFail(btscope))>*/";
    
JCode transMuExists(btscope, asg:muAssign(_,_), JGenie jg)
    = trans(asg, jg);
    
JCode transMuExists(btscope,ret: muReturn1(_,_), JGenie jg)
    = trans(ret, jg);

default JCode transMuExists(btscope, MuExp exp, JGenie jg){
    return
      "/*muExists*/<isEmpty(btscope) ? "" : "<asJavaName(btscope)>:"> 
      '    do {
      '        <trans2Void(exp, jg)>
      '    } while(false);\n";
}

// muAll

JCode trans(muAll(btscope, MuExp exp), JGenie jg)
    = transMuAll(btscope, exp, jg);
    
JCode transMuAll(btscope, muFail(btscope), JGenie jg)
    = "/*muAll <muAll(btscope, muFail(btscope))>*/";
    
JCode transMuAll(btscope, asg:muAssign(_,_), JGenie jg)
    = trans(asg, jg);
    
JCode transMuAll(btscope,ret: muReturn1(_,_), JGenie jg)
    = trans(ret, jg);

default JCode transMuAll(btscope, MuExp exp, JGenie jg){
    return
      "/*muAll*/<isEmpty(btscope) ? "" : "<asJavaName(btscope)>:"> 
      '    do {
      '        <trans2Void(exp, jg)>
      '    } while(false);\n";
}

// muSucceed/muFail

JCode trans(muSucceed(str label), JGenie jg)
    = "break <asJavaName(label)>; // muSucceed";

JCode trans(mf: muFail(str label), JGenie jg){
    if(startsWith(jg.getFunctionName(), label)){    // TODO:this is brittle, solve in JGenie
       // println(jg.getFunction().ftype);
        return jg.getFunction().ftype.ret == avoid() ? "throw $failReturnFromVoidException;"
                                                     : "return null;";
    }
    //if(/^CASE[0-9]+$/ := label){
    //    return "break <label>;";
    //}
    return "continue <asJavaName(label)>;" + (mf.comment? ? "/*<mf.comment>*/" : "");   
}
    
JCode trans(muBreak(str label), JGenie jg)
    = "break <asJavaName(label)>; // muBreak\n";
    
JCode trans(muContinue(str label), JGenie jg)
    = "continue <asJavaName(label)>;\n";

JCode trans(muForRange(str label, MuExp var, MuExp first, MuExp second, MuExp last, MuExp body, MuExp falseCont), JGenie jg){
    //TODO: cover all combinations int/real
    base = getName(var.atype);
    fst = jg.newTmp("fst"); fstContrib = "";
    scd = jg.newTmp("scd"); scdContrib = "";
    lst = jg.newTmp("lst"); lstContrib = "";
    dir = jg.newTmp("dir"); dirContrib = ""; dirKnown = false; dirUp = true;
    delta = jg.newTmp("delta"); deltaContrib = "";
    deltaVal = delta;
    
    if(muCon(int n) := first && getType(last) == areal()){
        first = muCon(1.0 * n);
    }
    
    if(muCon(_) := first) fst = trans(first, jg); else fstContrib = "final <atype2javatype(var.atype)> <fst> = <transWithCast(var.atype, first, jg)>;\n";
    if(muCon(_) := last) lst = trans(last, jg); else lstContrib = "final <atype2javatype(var.atype)> <lst> = <transWithCast(var.atype, last, jg)>;\n";
    
    testCode = "";
    if(muCon(int f) := first && muCon(int l) := last){
        dirKnown = true;
        dirUp = f < l;
        dirContrib = "final boolean <dir> = <f < l>;\n";
        testCode = dirUp ? "<transPrim("less", abool(), [var.atype, var.atype], [trans(var,jg), lst], jg)>.getValue()"
                         : "<transPrim("greater", abool(), [var.atype, var.atype], [trans(var,jg), lst], jg)>.getValue()";
    } else {
        dirContrib = "final boolean <dir> = <fst>.less(<lst>).getValue();\n";
        testCode = "<dir> ? <transPrim("less", abool(), [var.atype, var.atype], [trans(var,jg), lst], jg)>.getValue() 
                          : <transPrim("greater",abool(), [var.atype, var.atype], [trans(var,jg), lst], jg)>.getValue()";
    }
    
    if(muCon(int _) := first && muCon(int s) := second){
        if(s == 0){
            if(dirKnown){
               dirContrib = "";
               deltaVal = dirUp ? trans(muCon(1), jg) : trans(muCon(-1), jg);
            } else {
               deltaVal = "<dir> ? <trans(muCon(1), jg)> : <trans(muCon(-1), jg)>";
            }
        } else {
            deltaContrib = "final <atype2javatype(var.atype)> <delta> = <trans(second, jg)>.subtract(<fst>);\n";
        }
    
    } else {
        oneUp = muCon(var.atype == areal() ? 1.0 : 1);
        oneDown = muCon(var.atype == areal() ? -1.0 : -1);
       
        deltaCode = muCon(0) := second ? "<dir> ? <trans(oneUp, jg)> : <trans(oneDown, jg)>" : "<trans(second, jg)>.subtract(<fst>)";
        deltaContrib = "final <atype2javatype(var.atype)> <delta> = <deltaCode>;\n";
    }
    
    loop = "<isEmpty(label) ? "" : "<asJavaName(label)>:\n">for(<atype2javatype(var.atype)> <var.name> = <fst>; <testCode>; <var.name> = <transPrim("add", var.atype, [var.atype, var.atype], [trans(var,jg), deltaVal], jg)>){
           '    <trans2Void(body, jg)>}";
           
    if(!isEmpty(deltaContrib)){
        loop =  "if(<dir> ? $lessequal(<delta>, $RVF.integer(0)).not().getValue() : $less(<delta>, $RVF.integer(0)).getValue()) {
                '   <loop>
                '}";
    }
    return 
    "<fstContrib><lstContrib><dirContrib><deltaContrib>
    '<loop>
    '<trans2Void(falseCont, jg)>
    '";
}

JCode trans(muForRangeInt(str label, MuExp var, int ifirst, int istep, MuExp last, MuExp body, MuExp falseCont), JGenie jg){
    return 
    "<isEmpty(label) ? "" : "<asJavaName(label)>:\n">
    'for(int <var.name> = <ifirst>; <var.name> \<= <trans(last, jg)>; <var.name> += <istep>){
    '   <trans(body, jg)>
    '}
    '<trans2Void(falseCont, jg)>
    '";
}
         
JCode trans(muSwitch(str label, MuExp exp, list[MuCase] cases, MuExp defaultExp, bool useConcreteFingerprint), JGenie jg){
    noCaseMatched = "noCaseMatched_<exp.name>";
    fp = "Fingerprint.get<useConcreteFingerprint ? "Concrete" : "">Fingerprint(<exp.name>)";
    return "boolean <noCaseMatched> = true;
           '<asJavaName(label)>: switch(<fp>){
           '<for(muCase(int fingerprint, MuExp exp1) <- cases){>
           '    case <fingerprint>:
           '        if(<noCaseMatched>){
           '            <noCaseMatched> = false;
           '            <trans(exp1, jg)>
           '        }
           '        
           '<}>
           '    default: <defaultExp == muBlock([]) ? "" : semi(trans(defaultExp, jg))>
           '}\n
           ";
}

JCode genDescendantDescriptor(DescendantDescriptor descendant, JGenie jg){
    useConcreteFingerprint = "$RVF.bool(<descendant.useConcreteFingerprint>)";
    
    if(anode([]) in descendant.reachable_atypes || avalue() in descendant.reachable_atypes){
        return "new DescendantDescriptorAlwaysTrue(<useConcreteFingerprint>)";
    }
    
    reachable_atypes = "new io.usethesource.vallang.type.Type[]{<intercalate(", ", [atype2vtype(t, jg) | t <- descendant.reachable_atypes])>}";
    reachable_aprods = "new io.usethesource.vallang.IConstructor[]{<intercalate(", ", [jg.shareConstant(aprod2prod(t)) | t <- descendant.reachable_aprods])>}";
     
    return "new DescendantDescriptor(<reachable_atypes>, 
           '                         <reachable_aprods>, 
           '                         <useConcreteFingerprint>)";
}

JCode trans(muVisit(str visitName, MuExp exp, list[MuCase] cases, MuExp defaultExp, VisitDescriptor vdescriptor), JGenie jg){
    direction  = vdescriptor.direction  ? "BottomUp"   : "TopDown";
    progress   = vdescriptor.progress   ? "Continuing" : "Breaking";
    fixedpoint = vdescriptor.fixedpoint ? "Yes"        : "No";
    rebuild    = vdescriptor.rebuild    ? "Yes"        : "No";
    
    defaultCode = defaultExp == muBlock([]) ? "" : 
                  "    default: 
                  '        <trans(defaultExp, jg)>";
    fp = "Fingerprint.get<vdescriptor.descendant.useConcreteFingerprint ? "Concrete" : "">Fingerprint(<exp.var.name>)";
    return
      "$TRAVERSE.traverse(DIRECTION.<direction>, PROGRESS.<progress>, FIXEDPOINT.<fixedpoint>, REBUILD.<rebuild>, 
      '     <genDescendantDescriptor(vdescriptor.descendant, jg)>,
      '     <trans(exp.exp,jg)>,
      '     (IVisitFunction) (IValue <exp.var.name>, TraversalState $traversalState) -\> {
      '         <visitName>:switch(<fp>){
      '         <for(muCase(int fingerprint, MuExp exp) <- cases){>
      '             case <fingerprint>:
      '                 <trans(exp, jg)>
      '         <}>
      '         <defaultCode>
      '         }
      '         return <exp.var.name>;
      '     })";
}  

JCode trans(muDescendantMatchIterator(MuExp subject, DescendantDescriptor ddescriptor), JGenie jg)
    = "new DescendantMatchIterator(<trans(subject, jg)>, 
      '    <genDescendantDescriptor(ddescriptor, jg)>)";

JCode trans(muFailCase(str switchName), JGenie jg)
    = "break <switchName>;// switch\n";
    
JCode trans(muSucceedSwitchCase(str switchName), JGenie jg)
    = "break <switchName>;// succeedSwitch";
    
JCode trans(muSucceedVisitCase(str visitName), JGenie jg)
    = "$traversalState.setMatched(true); 
      'break <visitName>;";

// ---- muFailReturn ----------------------------------------------------------

JCode trans(muFailReturn(AType funType),  JGenie jg){
    currentFunctionName = jg.getFunction().name;
    if(startsWith(currentFunctionName, "$get")){
        idx = findLast(currentFunctionName, "_");
        fieldName = "??";
        if(idx > 0){
            fieldName = currentFunctionName[idx+1 .. ];
        }
        return "throw RuntimeExceptionFactory.noSuchField(\"<fieldName>\")";
    }
    return funType has ret && funType.ret == avoid() ? "throw $failReturnFromVoidException;"
                             : "return null;";
 }   
// ---- muCheckMemo -----------------------------------------------------------

JCode trans(muCheckMemo(AType funType, list[MuExp] args/*, map[str,value] kwargs*/, MuExp body), JGenie jg){
    cache = getMemoCache(jg.getFunction());
    kwpActuals = isEmpty(funType.kwFormals) ? "Collections.emptyMap()" : "$kwpActuals";
    returnCode = funType.ret == avoid() ? "return" : "return (<atype2javatype(funType.ret)>) $memoVal";
    return "final IValue[] $actuals = new IValue[] {<intercalate(",", [trans(arg, jg) | arg <- args])>};
           'IValue $memoVal = <cache>.lookup($actuals, <kwpActuals>);
           'if($memoVal != null) <returnCode>;
           '<trans(body, jg)>";
}

// ---- muMemoReturn ----------------------------------------------------------

JCode trans(muMemoReturn0(AType funType, list[MuExp] args), JGenie jg){
    cache = getMemoCache(jg.getFunction());
    kwpActuals = isEmpty(funType.kwFormals) ? "Collections.emptyMap()" : "$kwpActuals";
    return "$memoVal = $RVF.bool(true);
           '<cache>.store($actuals, <kwpActuals>, $memoVal);
           'return;";
}

JCode trans(muMemoReturn1(AType funType, list[MuExp] args, MuExp functionResult), JGenie jg){
    cache = getMemoCache(jg.getFunction());
    kwpActuals = isEmpty(funType.kwFormals) ? "Collections.emptyMap()" : "$kwpActuals";
    return "$memoVal = <trans(functionResult, jg)>;
           '<cache>.store($actuals, <kwpActuals>, $memoVal);
           'return (<atype2javatype(funType.ret)>)$memoVal;";
}
           
// Lists of expressions

JCode trans(muBlock(list[MuExp] exps), JGenie jg){
    return "<for(exp <- exps){><trans2Void(exp, jg)><}>";
}
   
JCode trans(muValueBlock(AType t, list[MuExp] exps), JGenie jg){
    return "<for(exp <- exps[0..-1]){><trans2Void(exp, jg)><}> 
           '<trans(exps[-1], jg)>";
}

// Exceptions
       
JCode trans(muThrow(muTmpNative(str name, loc fuid, nativeException()), loc src), JGenie jg){
    return "throw <name>;";
}

JCode trans(muThrow(MuExp exp, loc src), JGenie jg)
    = muTmpNative(str name, loc fuid, nativeException()) := exp 
      ? "throw <name>;" 
      : "throw new Throw(<trans(exp, jg)>);";

JCode trans(muTry(MuExp exp, MuCatch \catch, MuExp \finally), JGenie jg){
    finallyCode = trans2Void(\finally, jg);
    return "try {
           '     <trans2Void(exp, jg)>
           '}<trans(\catch, jg)>
           '<if(!isEmpty(finallyCode)){>finally { 
           '    <finallyCode>} <}>
           ";
}  

// A Java StackOverflowError is turned into the Rascal exception StackOverflow() (as in the interpreter),
// so that it can be caught by a Rascal catch clause (and is rethrown as Rascal exception otherwise).
JCode trans(muCatch(MuExp thrown_as_exception, MuExp thrown, MuExp body), JGenie jg){
    caught = "<thrown_as_exception.name>_caught";
    return " catch (Throw | StackOverflowError <caught>) {
           '    final Throw <thrown_as_exception.name> = <caught> instanceof Throw ? (Throw) <caught> : RuntimeExceptionFactory.stackOverflow();
           '    IValue <thrown.name> = <thrown_as_exception.name>.getException();
           '   
           '    <trans2Void(body, jg)>
           '}";
}

str getIntegerFor(MuExp exp)
    = producesNativeInt(exp) ? "" : ".getValue()";
    
// ---- trans2Native ---------------------------------------------------------
 
 JCode trans2Native(MuExp exp, nativeInt(), JGenie jg)
    = trans2NativeInt(exp, jg);
    
JCode trans2Native(MuExp exp, nativeBool(), JGenie jg)
    = trans2NativeBool(exp, jg);  
    
JCode trans2Native(MuExp exp, NativeKind nkind, JGenie jg) 
    = trans(exp, jg);
    
JCode trans2NativeBool(muCon(bool b), JGenie jg)
    = "<b>";
 
default JCode trans2NativeBool(MuExp exp, JGenie jg)
    = producesNativeBool(exp) ? trans(exp, jg) : "(<transWithCast(abool(), exp, jg)>).getValue()";
  
JCode trans2NativeInt(muCon(int n), JGenie jg)
    = "<n>";
    
default JCode trans2NativeInt(MuExp exp, JGenie jg)
    = producesNativeInt(exp) ? trans(exp, jg) : "<transWithCast(aint(),exp, jg)>.intValue()";
    //= "<trans(exp, jg)><producesNativeInt(exp) ? "" : ".intValue()">";
    
JCode trans2IInteger(MuExp exp, JGenie jg)
    = producesNativeInt(exp) ? "$RVF.integer(<trans(exp, jg)>)" : trans(exp, jg);
    
JCode trans2IBool(MuExp exp, JGenie jg)
    = producesNativeBool(exp) ? "$RVF.bool(<trans(exp, jg)>)" : trans(exp, jg);

// ----

JCode trans2NativeStr(muCon(str s), JGenie jg)
    = "\"" + escapeForJ(s) + "\"";
    
JCode trans2NativeStr(MuExp exp, JGenie jg)
    = "org.rascalmpl.values.parsetrees.TreeAdapter.yield(<trans(exp, jg)>)"
    when isSyntaxType(getType(exp));
    
default JCode trans2NativeStr(MuExp exp, JGenie jg)
    = "<transWithCast(astr(), exp, jg)>.getValue()";
        
JCode trans2NativeRegExpStr(muCon(str s), JGenie jg){
    res = "\"" + escapeForJRegExp(s) + "\"";
    return res;
} 
default JCode trans2NativeRegExpStr(MuExp exp, JGenie jg){
    return trans(exp, jg);
}

// -----

JCode trans(muRequireNonNegativeBound(MuExp idx), JGenie jg)
    = "if(<trans2NativeInt(idx, jg)> \<= 0){
      ' throw RuntimeExceptionFactory.indexOutOfBounds(<trans2IInteger(idx, jg)>);
      '}\n";
 
JCode trans(muEqual(MuExp exp1, MuExp exp2), JGenie jg){
    return "<trans(exp1, jg)>.equals(<trans(exp2, jg)>)";
}
    
JCode trans(muMatch(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans(exp1, jg)>.match(<trans(exp2, jg)>)";
    
    
JCode trans(muMatchAndBind(MuExp exp1, AType tp), JGenie jg){
   // Rename the type parameters of the actual type to keep the bindings hygienic (e.g., for curry(curry, f))
   return "<jg.accessType(tp)>.match($renameTypeParameters(<trans(exp1, jg)>.getType()), $typeBindings)";
}
      
JCode trans(muEqualNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans2NativeInt(exp1, jg)> == <trans2NativeInt(exp2, jg)>";
    
JCode trans(muValueIsSubtypeOf(MuExp exp, AType tp), JGenie jg)
    = !isVarOrTmp(exp) && exp has atype && asubtype(exp.atype, tp)
      ? "true"
      : "$isSubtypeOf(<trans(exp, jg)>.getType(),<jg.accessType(tp)>)";

JCode trans(muValueIsSubtypeOfValue(MuExp exp1, MuExp exp2), JGenie jg)
    ="$isSubtypeOf(<trans(exp1, jg)>.getType(),<trans(exp2, jg)>.getType())";

JCode trans(muValueIsSubtypeOfInstantiatedType(MuExp exp, AType tp), JGenie jg){ 
    return !isVarOrTmp(exp) && exp has atype && asubtype(exp.atype, tp) 
           ? "true"
           : "$isSubtypeOf(<trans(exp, jg)>.getType(),<jg.accessType(tp)>.instantiate($typeBindings))";   
} 

JCode trans(muValueIsNonVoidSubtypeOf(MuExp exp, AType tp), JGenie jg){ 
    return !isVarOrTmp(exp) && exp has atype && asubtype(exp.atype, tp) && exp.atype != avoid()
           ? "true"
           : "<jg.accessType(tp)>.instantiate($typeBindings) != $TF.voidType() && $isSubtypeOf(<trans(exp, jg)>.getType(),<jg.accessType(tp)>)"; 
           //: "<jg.accessType(tp)>.instantiate($typeBindings) != $TF.voidType() && $isSubtypeOf(<trans(exp, jg)>.getType(),<jg.accessType(tp)>.instantiate($typeBindings))";   
} 

JCode trans(m:muValueIsComparable(MuExp exp, AType tp), JGenie jg){
    return !isVarOrTmp(exp) && exp has atype && asubtype(exp.atype, tp) 
           ? "true"
           : "$isComparable(<trans(exp, jg)>.getType(), <jg.accessType(tp)>)";   
} 

JCode trans(muValueIsComparableWithInstantiatedType(MuExp exp, AType tp), JGenie jg){ 
    return !isVarOrTmp(exp) && exp has atype && comparable(exp.atype, tp) 
           ? "true"
           : "$isComparable(<trans(exp, jg)>.getType(), <jg.accessType(tp)>.instantiate($typeBindings))";   
} 

JCode trans(muHasTypeAndArity(AType atype, int arity, MuExp exp), JGenie jg){
    v = trans(exp, jg);
    t = atype2javatype(atype);
    switch(getName(atype)){
        case "atuple": return "<v> instanceof <t> && ((<t>)<v>).arity() == <arity>";
    }
    throw "muHasTypeAndArity: <atype>, <arity>";
}

JCode trans(muHasNameAndArity(AType atype, AType consType, MuExp name, int arity, MuExp exp), JGenie jg){
    t = atype2javatype(atype);
    v = trans(exp, jg);
    switch(consType){
        case a: aadt(str adtName, list[AType] _, SyntaxRole _):{
            full_adt_name = "<jg.getATypeAccessor(consType)><getUniqueADTName(a)>";
            return "<v> instanceof IConstructor && (((IConstructor)<v>).arity() == <arity> && ((IConstructor)<v>).getType().equivalent(<full_adt_name>))";
            }
        case acons(AType adt, list[AType] fields, list[Keyword] _):
            // Only the constructor in the pattern counts: a subject with a nonterminal type can also be matched
            // against the constructors of Tree itself, as in appl(prod, args) := subject
            if(isNonTerminalAType(consType)){
                  return "$nonterminal_has_name_and_arity(<v>, \"<asUnqualifiedName(consType.alabel)>\", <size(fields)>)";
            } else {
            return "$has_type_and_arity(<v>, <jg.getATypeAccessor(consType)><atype2idpart(consType)>, <arity>)";
                //return "$has_arity(<v>, <arity>) && ((IConstructor)<v>).getConstructorType().equivalent(<jg.getATypeAccessor(consType)><atype2idpart(consType)>)";
            }
        default:
            return "<v> instanceof INode && ((INode)<v>).arity() == <arity> && ((INode)<v>).getName().equals(<trans2NativeStr(name,jg)>)";
    }
}

JCode trans(muIsInitialized(MuExp exp), JGenie jg){
    return "(<trans(exp, jg)> != null)";
}

JCode trans(muIsDefinedValue(MuExp exp), JGenie jg)
    = "$is_defined_value(<trans(exp, jg)>)";

JCode nonVoidCast(AType atype)
    = atype == avoid() ? "" : "(<atype2javatype(atype)>)";
    
JCode trans(muGetDefinedValue(MuExp exp, AType atype), JGenie jg)
    = "(<nonVoidCast(atype)>$get_defined_value(<trans(exp, jg)>))";
    
// muSize

JCode trans(muSize(MuExp exp, AType atype), JGenie jg)
    = transMuSize(exp, atype, jg);

JCode transMuSize(MuExp exp, atype:aset(_), JGenie jg)
    = "<transWithCast(atype, exp, jg)>.size()";

JCode transMuSize(MuExp exp, atype:\iter(_), JGenie jg)
    = "<transWithCast(atype, exp, jg)>.getArgs().length()";
    
JCode transMuSize(MuExp exp, atype:\iter-seps(_,_), JGenie jg)
    = "<transWithCast(atype, exp, jg)>.getArgs().length()";

JCode transMuSize(MuExp exp, atype:\iter-star(_), JGenie jg)
    = "<transWithCast(atype, exp, jg)>.getArgs().length()";
    
JCode transMuSize(MuExp exp, atype:\iter-star-seps(_,_), JGenie jg)
    = "<transWithCast(atype, exp, jg)>.getArgs().length()";
    
JCode transMuSize(MuExp exp, atype:\opt(_), JGenie jg)
   = "<transWithCast(atype, exp, jg)>.getArgs().length()";
 
default JCode transMuSize(MuExp exp, AType atype, JGenie jg){
   return "<transWithCast(atype, exp, jg)>.length()";
}

JCode trans(muTreeListSize(MuExp exp, AType atype), JGenie jg){
    tr = trans(exp, jg);
    return "org.rascalmpl.values.parsetrees.TreeAdapter.getArgs((ITree)<tr>).length()";
}

// muHasField
JCode makeConsList(set[AType] consesWithField, JGenie jg){
    return isEmpty(consesWithField) ? "" : ", " + intercalate(", ", [" <jg.accessType(tp)>" | tp <- consesWithField ]);
}

JCode trans(muHasField(MuExp exp, AType tp, str fieldName, set[AType] consesWithField), JGenie jg){
    return  isADTAType(tp) ? "$aadt_has_field(<transWithCast(tp, exp, jg)>,\"<fieldName>\"<makeConsList(consesWithField, jg)>)" 
                          : "$anode_has_field(<transWithCast(tp, exp, jg)>,\"<fieldName>\")";
}
// muSubscript
JCode trans(muSubscript(MuExp exp, AType atype, MuExp idx), JGenie jg){
    if(overloadedAType(rel[loc, IdRole, AType] overloads) := atype){
        atype = lubList(toList(overloads<2>));
    }
    if(isNonTerminalAType(atype) && (!isIterType(atype) || \opt(_) := atype)){
        // Patterns such as appl(prod, args) need the children of the tree constructor itself,
        // while the primitive "subscript" selects from the AST arguments of a nonterminal
        return "$subscript_int(<transWithCast(atype, exp, jg)>, <trans2NativeInt(idx, jg)>)";
    }
    return trans(muPrim("subscript", avalue(), [atype, aint()], [exp, idx], |unknown:///|), jg);
    //return "$subject_subscript(<trans(exp, jg)>, <trans2NativeInt(idx, jg)>)";
}

JCode trans(muIterSubscript(MuExp exp, AType atype, MuExp idx), JGenie jg){
    return "$iter_subscript(<trans(exp, jg)>, <trans2NativeInt(idx, jg)>)";
}

// Native integers

JCode trans(muIncNativeInt(MuExp var, MuExp exp), JGenie jg)
    = muCon(int n) := exp ? "<trans(var, jg)> += <n>;\n" :  "<trans(var, jg)> += <trans(exp, jg)>;\n";
    
JCode trans(muSubNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans2NativeInt(exp1, jg)> - <trans2NativeInt(exp2, jg)>";
    
JCode trans(muAddNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans2NativeInt(exp1, jg)> + <trans2NativeInt(exp2, jg)>";
    
JCode trans(muMulNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "(<trans2NativeInt(exp1, jg)>) * (<trans2NativeInt(exp2, jg)>)"; 

JCode trans(muAbsNativeInt(MuExp exp), JGenie jg)
    = "Math.abs(<trans2NativeInt(exp, jg)>)";
    
JCode trans(muGreaterEqNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans2NativeInt(exp1, jg)> \>= <trans2NativeInt(exp2, jg)>";

JCode trans(muLessNativeInt(MuExp exp1, MuExp exp2), JGenie jg)
    = "<trans2NativeInt(exp1, jg)> \< <trans2NativeInt(exp2, jg)>";

JCode trans(muToNativeInt(MuExp exp), JGenie jg)
    = trans2NativeInt(exp, jg);
    
JCode trans(muAndNativeBool(MuExp exp1, MuExp exp2), JGenie jg){
    v1 = trans2NativeBool(exp1, jg);
    v2 = trans2NativeBool(exp2, jg);
    return v1 == "true" ? v2
                        : (v2 == "true" ? v1 : "<v1> && <v2>");
}

JCode trans(muNotNativeBool(MuExp exp), JGenie jg){
    v = trans2NativeBool(exp, jg);
    return v == "true" ? "false" : "!<v>";                              
}

JCode trans(muSubList(MuExp lst, MuExp from, MuExp len), JGenie jg)
    = "<trans(lst, jg)>.sublist(<trans(from, jg)>, <trans(len, jg)>)";

JCode trans(muConcreteSubList(MuExp lst, MuExp from, MuExp len, MuExp delta), JGenie jg)
    = "$concreteSubList(<trans(lst, jg)>, <trans2NativeInt(from, jg)>, <trans2NativeInt(len, jg)>, <trans2NativeInt(delta, jg)>)";

JCode trans(muConcreteListMatch(MuExp lst1, MuExp lst2, MuExp delta), JGenie jg)
    = "$concreteListMatch((ITree)<trans(lst1, jg)>, (ITree)<trans(lst2, jg)>, <trans2NativeInt(delta, jg)>)";
    
// Regular expressions

JCode trans(muRegExpCompile(MuExp regExp, MuExp subject), JGenie jg){
    return "$regExpCompile(<trans2NativeRegExpStr(regExp, jg)>, <trans2NativeStr(subject, jg)>)";
}    
JCode trans(muRegExpBegin(MuExp matcher), JGenie jg)
    = "<trans(matcher, jg)>.start()";
    
JCode trans(muRegExpEnd(MuExp matcher), JGenie jg)
    = "<trans(matcher, jg)>.end()";

JCode trans(muRegExpFind(MuExp matcher), JGenie jg)
    =  "<trans(matcher, jg)>.find()";

JCode trans(muRegExpSetRegion(MuExp matcher, int begin, int end), JGenie jg)
    =  "<trans(matcher, jg)>.region(<begin>, <end>)";

JCode trans(muRegExpGroup(MuExp matcher, int n), JGenie jg)
    = "$RVF.string(<trans(matcher, jg)>.group(<n>))";
 
 JCode trans(muRegExpSetRegionInVisit(MuExp matcher), JGenie jg)
    = "<trans(matcher, jg)>.region($traversalState.getBegin(),$traversalState.getEnd());\n";
    
 JCode trans(muRegExpSetMatchedInVisit(MuExp matcher), JGenie jg)
    = "$traversalState.setBegin(<trans(matcher, jg)>.start());
      '$traversalState.setEnd(<trans(matcher, jg)>.end());\n";

JCode trans(muStringSetMatchedInVisit(int len), JGenie jg)
    = "$traversalState.setEnd($traversalState.getBegin() + <len>);\n";
    
// String templates

JCode trans(muTemplate(str initial), JGenie jg){
    return "new Template($RVF, \"<escapeAsJavaString(initial)>\")";
}

JCode trans(muTemplateBeginIndent(MuExp template, str indent), JGenie jg)
    = "<trans(template, jg)>.beginIndent(\"<indent>\");\n";
    
JCode trans(muTemplateEndIndent(MuExp template, str unindent), JGenie jg)
    = "<trans(template, jg)>.endIndent(\"<escapeAsJavaString(unindent)>\");\n";

// muTemplateAdd

JCode trans(muTemplateAdd(MuExp template, AType atype, value exp), JGenie jg){
    return transMuTemplateAdd(template, atype, exp, jg);
}
JCode transMuTemplateAdd(MuExp template, AType atype, muCon(str s), JGenie jg)
    = "<trans(template, jg)>.addStr(\"<escapeAsJavaString(s)>\");\n";
    
JCode transMuTemplateAdd(MuExp template, AType atype, str s, JGenie jg){
    if(isEmpty(s)) return "";
    return "<trans(template, jg)>.addStr(\"<escapeAsJavaString(s)>\");\n";
}
    
default JCode transMuTemplateAdd(MuExp template, AType atype, MuExp exp, JGenie jg){
    if(isStrAType(getType(exp))){
        return "<trans(template, jg)>.addStr(<trans2NativeStr(exp,jg)>);\n";
    }
    if(isStrAType(atype)){
        return "<trans(template, jg)>.addStr(<transWithCast(atype, exp, jg)>.getValue());\n";
    }
    if(producesNativeBool(exp)){
        return "<trans(template, jg)>.addVal($RVF.bool(<trans(exp,jg)>));\n";
    }
    if(producesNativeInt(exp)){
        return "<trans(template, jg)>.addVal($RVF.integer(<trans(exp,jg)>));\n";
    }
    return "<trans(template, jg)>.addVal(<trans(exp,jg)>);\n";
}

JCode trans(muTemplateClose(MuExp template), JGenie jg)
    = "<trans(template, jg)>.close()";
    
// ---- Catch all ------------------------------------------------------------------

default JCode trans(MuExp exp, JGenie jg){
    iprintln(exp);
    throw "Cannot translate <exp>";
}
