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
module  lang::rascalcore::compile::Compile

import Message;
import String;
import util::Reflective;
import util::Benchmark;
import IO;
import Set;
import ValueIO;
import util::Monitor; 
 
extend lang::rascalcore::check::Checker;
import lang::rascalcore::check::RascalConfig;

import lang::rascalcore::compile::Rascal2muRascal::RascalModule;

import lang::rascalcore::compile::muRascal2Java::CodeGen;

import lang::rascalcore::compile::CompileTimeError;
import lang::rascalcore::compile::util::Names;

data ModuleStatus;

list[Message] compile1(MODID moduleId, lang::rascal::\syntax::Rascal::Module M, map[MODID,TModel] transient_tms, ModuleStatus ms, RascalCompilerConfig compilerConfig){    
    qualifiedModuleName = moduleId2moduleName(moduleId);
    pcfg = ms.pathConfig;
    tm = transient_tms[moduleId];
    //iprintln(tm, lineLimit=10000);
    if(errorsPresent(tm)){
        return tm.messages;
    }
    
    className = asBaseClassName(qualifiedModuleName);
    interfaceName = asBaseInterfaceName(qualifiedModuleName);
    
    genSourcesDir = getGeneratedSrcsDir(qualifiedModuleName, pcfg);  
    
    
    interfaceFile =  genSourcesDir + "<interfaceName>.java";
    classFile = genSourcesDir + "<className>.java";
    genTestSourcesDir = getGeneratedTestSrcsDir(qualifiedModuleName, pcfg);  
    testClassFile = genTestSourcesDir + "<className>Tests.java";
    
    resourcesDir = getGeneratedResourcesDir(qualifiedModuleName, pcfg);
    constantsFile = resourcesDir + "<className>.constants";
    
    <tplFound, tplFile> = getTPLReadLoc(qualifiedModuleName, pcfg);
   
    // if(tplFound && exists(classFile) && lastModified(classFile) > lastModified(tplFile)){
    //     println("Reusing compiled Java file for: <qualifiedModuleName>");
    //     return tm.messages;
    // }
    
    <tm, muMod> = r2mu(M, tm, compilerConfig);
   
    if(errorsPresent(tm)){
        for(msg:error(_,_) <- tm.messages){
            println(msg);
        }
        return tm.messages;
    }
        
    imports = { imp | <m1, importPath(), imp> <- ms.paths, m1 == moduleId };
    extends = { ext | <m1, extendPath(), ext > <- ms.paths, m1 == moduleId };
    tmodels = ();
    for(m <- imports + extends, hasProperty(m, ms, tpl_uptodate())){
        if(m in transient_tms){
            tmodels[m] = transient_tms[m];
        } else {
            <found, tpl, ms> = getTModelForModule(m, ms);
            tmodels[m] = tpl;
        }
    }
    // tmodels[qualifiedModuleName] = tm;
    ms = addTModel(moduleId, tm, ms);
        
    <the_interface, the_class, the_test_class, constants> = muRascal2Java(muMod, ms);
    // <the_interface, the_class, the_test_class, constants> = muRascal2Java(muMod, tmodels, ms.moduleLocs, pcfg);
     
    writeFile(interfaceFile, the_interface);
    writeFile(classFile, the_class);
    if(compilerConfig.logWrittenFiles) println("Written: <classFile>");
        
    if(!isEmpty(the_test_class)){
        writeFile(testClassFile, the_test_class);
        if(compilerConfig.logWrittenFiles) println("Written: <testClassFile>"); 
    }
    if(size(constants) > 0){
        writeBinaryValueFile(constantsFile, <size(constants), md5Hash(constants), constants>, optimizeSharing = true);
        if(compilerConfig.logWrittenFiles) println("Written: <constantsFile>"); 
    } else {
        try {
            remove(constantsFile);
        } catch e:{
            throw "Could not delete constants file <constantsFile>: <e>";
        }
    }
    
           
    return tm.messages;
}

list[Message] compile(list[loc] moduleLocs, RascalCompilerConfig compilerConfig) {
    return [info("not yet implemented", moduleLocs[0])];
}

@doc{Compile a Rascal source module (given at a location) to Java}
list[Message] compile(loc moduleLoc, RascalCompilerConfig compilerConfig) {

    pcfg = compilerConfig.typepalPathConfig;
    msgs = validatePathConfigForCompiler(pcfg, moduleLoc);
    if(!isEmpty(msgs)){
        return toList(msgs);
    }
    moduleName = "**unknown**";
    try {
        moduleName = getRascalModuleName(moduleLoc, pcfg);
    } catch str e: {
        return [ error("Cannot find name for location, reason: <e>", moduleLoc) ];
    }
    return compile(moduleName, compilerConfig);
}

@doc{Compile a Rascal source module (given as qualifiedModuleName) to Java}
list[Message] compile(str qualifiedModuleName, RascalCompilerConfig compilerConfig){
    return compile([qualifiedModuleName], compilerConfig);
}

@doc{Compile a list of Rascal source modules to Java}
list[Message] compile(list[str] qualifiedModuleNames, RascalCompilerConfig compilerConfig){
    pcfg = compilerConfig.typepalPathConfig;
    msgs = validatePathConfigForCompiler(pcfg, |unknown:///|);
    if(!isEmpty(msgs)){
        return toList(msgs);
    }

    if(compilerConfig.verbose) { println("Compiling .. <qualifiedModuleNames>"); }
    
    start_comp = cpuTime();   
    ms = rascalTModelForNames(qualifiedModuleNames, compilerConfig, compile1);
      
    comp_time = (cpuTime() - start_comp)/1000000;
    if(compilerConfig.verbose) { println("Compiled ... <qualifiedModuleNames> in <comp_time> ms [total]"); }
	return [*(ms.messages[moduleName2moduleId(m)] ? {}) |  m <- qualifiedModuleNames];
}

int main(
    PathConfig pcfg               = pathConfig(), 
    list[loc] \modules            = [],
    // Control message level
    bool warnUnused               = true,
    bool warnUnusedFormals        = true,
    bool warnUnusedVariables      = true,
    bool warnUnusedPatternFormals = true,
    bool infoModuleChecked        = false,

    bool errorsAsWarnings         = false,
    bool warningsAsErrors         = false,

    // Debugging options
    bool verbose                  = false,
    bool logImports               = false,
    bool logWrittenFiles          = false,
    bool logPathConfig            = false,
   
   // Code generation options
    bool optimizeVisit            = true,         // Options for compiler developer
    bool enableAsserts            = true,    
    loc license                   = |unknown:///|
    ) {

    pcfg.generatedResources = pcfg.bin;
    pcfg.generatedTestResources = pcfg.bin;

    rascalConfig = rascalCompilerConfig(pcfg,
        warnUnused               = warnUnused,
        warnUnusedFormals        = warnUnusedFormals,
        warnUnusedVariables      = warnUnusedVariables,
        warnUnusedPatternFormals = warnUnusedPatternFormals,
        infoModuleChecked        = infoModuleChecked,

        errorsAsWarnings         = errorsAsWarnings,
        warningsAsErrors         = warningsAsErrors,
        
        verbose                  = verbose,
        logImports               = logImports,
        logWrittenFiles          = logWrittenFiles,
        logPathConfig            = logPathConfig,
        
        optimizeVisit            = optimizeVisit,
        enableAsserts            = enableAsserts,
        license                  = license
    );

    list[Message] messages = [];
    if (\modules == []) {
        // the `compile` function throws EmptyList() on an empty list of modules
        messages = [ info("No modules to compile.", |unknown:///|) ];
    }
    else {      
        messages = compile(\modules, rascalConfig);
    }
    
    return mainMessageHandler(messages, projectRoot=pcfg.projectRoot, errorsAsWarnings=errorsAsWarnings, warningsAsErrors=warningsAsErrors); 
}