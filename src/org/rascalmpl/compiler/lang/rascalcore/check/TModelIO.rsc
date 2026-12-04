@license{
Copyright (c) 2018-2026, NWO-I CWI, Swat.engineering and Paul Klint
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
@synopsis{
Utility functions to save/load `TModel` values to/from TPL files
}
@bootstrapParser
module lang::rascalcore::check::TModelIO

import Exception;
import IO;
import List;
import String;
import ValueIO;
import lang::rascalcore::CompilerPathConfig;
import lang::rascalcore::check::BasicRascalConfig;
import lang::rascalcore::check::LogicalLocations;
import lang::rascalcore::compile::util::Names;
import util::Memo;

bool traceTPL = false;

// -- Saving/loading TPL files --

void saveTModel(MODID moduleId, TModel tm, PathConfig pcfg) throws IO {
    if (<_, loc l> := getTPLWriteLoc(moduleId, pcfg)) {
        if (traceTPL) println("saveTModel: Saving `<tm.modelName>` to <l>...");
        writeTplFile(l, tm);
    } else {
        throw IO("Cannot find TPL location for <moduleId>");
    }
}

TModel loadTModel(MODID moduleId, PathConfig pcfg) throws IO {
    if (<true, loc l> := getTPLReadLoc(moduleId, pcfg)) {
        if (traceTPL) println("loadTModel: Loading `<tm.modelName>` from <l>...");
        TModel tm = readTplFile(l);
        validateRascalTplVersion(tm, l);
        return tm;
    } else {
        throw IO("Cannot find TPL location for <moduleId>");
    }
}

// -- TPL file locations --

tuple[bool, loc] getTPLWriteLoc(MODID moduleId, PathConfig pcfg){
    assert isModuleId(moduleId) : "getTPLWriteLoc: <moduleId>";
    qualifiedModuleName = moduleId2moduleName(moduleId);
    fileName = "<asFileName(qualifiedModuleName)>.tpl";
    tplLoc = getGeneratedResourcesDir(qualifiedModuleName, pcfg) + fileName;
    return <exists(tplLoc), tplLoc>;
}

tuple[bool, loc] getTPLReadLoc(str qualifiedModuleName, PathConfig pcfg)
    =  getTPLReadLoc(moduleName2moduleId(qualifiedModuleName), pcfg);

tuple[bool, loc] getTPLReadLoc(MODID moduleId, PathConfig pcfg){
    assert isModuleId(moduleId) : "getTPLReadLoc: <moduleId>";
    parts = split("/", moduleId.path);
    parts = parts[0 .. size(parts)-1] + "$<parts[-1]>";
    fileName = intercalate("/", parts) + ".tpl";
    dirName = makeDirName(parts);

    for (loc dir <- [pcfg.generatedResources, pcfg.bin] + pcfg.libs){ // In a bin or lib directory?
        fileLoc = dir + "<getCompiledPackage()>" + fileName;
        if (exists(fileLoc)){
           if (traceTPL) println("getTPLReadLoc: <moduleId> =\> <fileLoc>");
           return <true, fileLoc>;
        }
    }
    return <false, |error:///|>;
}

// -- Writing/reading TPL files (including memoization) --

private type[TModel] ReifiedTModel = #TModel; // Precomputed for efficiency

// Auxiliary global variables to mock `readTplFile` calls (in the body of `writeTplFile`)
private tuple[loc, value, TModel] readTplFileCallNone = <|unknown:///|, 0, tmodel()>;
private tuple[loc, value, TModel] readTplFileCall = readTplFileCallNone;

private void writeTplFile(loc l, TModel tm) {
    writeBinaryValueFile(l, tm, optimizeSharing = true);
    if (traceTPL) println("writeTplFile: Written `<tm.modelName>` to <l>");

    // Force `tm` to be memoized by mocking a `readTplFile` call
    value stamp = toStamp(l);
    readTplFileCall = <l, stamp, tm>;
    readTplFile(l, stamp);
}

private TModel readTplFile(loc l) {
    return readTplFile(l, toStamp(l));
}

@memo={expireAfter(minutes=10), maximumSize(1000)}
private TModel readTplFile(loc l, value stamp) {
    // Special case (mock call to force memoization)
    if (<l, stamp, TModel tm> := readTplFileCall) {
        readTplFileCall = readTplFileCallNone;
        return tm;
    }
    // General case
    TModel tm = readBinaryValueFile(ReifiedTModel, l);
    if (traceTPL) println("readTplFile: Read `<tm.modelName>` from <l>");
    return tm;
}

private value toStamp(loc l) {
    return md5HashFile(l);
}