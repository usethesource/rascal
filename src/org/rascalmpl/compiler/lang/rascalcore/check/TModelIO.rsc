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
        if (traceTPL) println("saveTModel: Saved TModel of <moduleId>");
    } else {
        throw IO("Cannot find TPL location for <moduleId>");
    }
}

TModel loadTModel(MODID moduleId, PathConfig pcfg) throws IO {
    if (<true, loc l> := getTPLReadLoc(moduleId, pcfg)) {
        if (traceTPL) println("loadTModel: Loading TModel of <moduleId>...");
        TModel tm = readTplFile(l);
        if (traceTPL) println("loadTModel: Loaded TModel of `<tm.modelName>` from <l>");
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
    tplLoc = binFile(qualifiedModuleName, (pcfg.generatedResources ? pcfg.bin), fileConfig(targetRoot=getCompiledPackage(qualifiedModuleName, pcfg)));
    return <exists(tplLoc), tplLoc>;
}

tuple[bool, loc] getTPLReadLoc(str qualifiedModuleName, PathConfig pcfg)
    =  getTPLReadLoc(moduleName2moduleId(qualifiedModuleName), pcfg);

tuple[bool, loc] getTPLReadLoc(MODID moduleId, PathConfig pcfg){
    assert isModuleId(moduleId) : "getTPLReadLoc: <moduleId>";
    qualifiedModuleName = moduleId2moduleName(moduleId);
    for (loc dir <- [pcfg.generatedResources, pcfg.bin] + pcfg.libs){ // In a bin or lib directory?
        try {
            fileLoc = binFile(qualifiedModuleName, dir, fileConfig(targetRoot=getCompiledPackage(qualifiedModuleName, pcfg)));
            if (exists(fileLoc)){
                if (traceTPL) println("getTPLReadLoc: <moduleId> =\> <fileLoc>");
                return <true, fileLoc>;
            }
        } catch IO(_): { ; /* ignored; try the next folder */ }
    }
    return <false, |error:///|>;
}

// -- Writing/reading TPL files (including memoization) --

private void writeTplFile(loc l, TModel tm) {
    tplFiles.write(l, tm);
}

private TModel readTplFile(loc l) {
    return tplFiles.read(l);
}

private type[TModel] ReifiedTModel = #TModel; // Precomputed for efficiency

private FileCache[TModel] tplFiles = newFileCache(
    // Default writer of TPL files
    void(loc l, TModel tm) { 
        writeBinaryValueFile(l, tm, optimizeSharing = true);
        if (traceTPL) println("writeTplFile: Written `<tm.modelName>` to <l>");
    },
    // Default reader of TPL files
    TModel(loc l) {
        TModel tm = readBinaryValueFile(ReifiedTModel, l);
        if (traceTPL) println("readTplFile: Read `<tm.modelName>` from <l>");
        return tm;
    }
);

// -- Generic caching --

@synopsis{
Representation of a collection of files. The contents of the files in the
collection are represented as `&T` values and cached through memoization.
}
data FileCache[&T] = files(
    void(loc, &T) write, // Use default writer
    void(loc, &T, FileCacheWriter[&T]) writeWithWriter,
    &T(loc) read, // Use default reader
    &T(loc, FileCacheReader[&T]) readWithReader
);

alias FileCacheWriter[&T] = void(loc, &T);
alias FileCacheReader[&T] = &T(loc);

FileCache[&T] newFileCache(FileCacheWriter[&T] defaultWriter, FileCacheReader[&T] defaultReader) {

    // Computes a value when it hasn't been memoized yet for (the arguments of)
    // the next `access` call. It must be set right before each such a call.
    &T(loc, datetime) accessIfNotMemoizedNone = &T(loc _l, datetime _stamp) { throw NotImplemented("`accessIfNotMemoized` should be set right before `access` is called"); };
    &T(loc, datetime) accessIfNotMemoized = accessIfNotMemoizedNone;

    void FileCache_write(loc l, &T v) {
        FileCache_writeWithWriter(l, v, defaultWriter);
    }

    void FileCache_writeWithWriter(loc l, &T v, FileCacheWriter[&T] writer) {
        writer(l, v);
        accessIfNotMemoized = &T(loc _l, datetime _stamp) { return v; };
        access(l, toStamp(l)); // Force caching through memoization
        accessIfNotMemoized = accessIfNotMemoizedNone; // Reset to ensure values referred to in the closure can be GC'ed
    }

    &T FileCache_read(loc l) {
        return FileCache_readWithReader(l, defaultReader);
    }

    &T FileCache_readWithReader(loc l, FileCacheReader[&T] reader) {
        accessIfNotMemoized = &T(loc l, datetime _stamp) { return reader(l); };
        &T v = access(l, toStamp(l));
        accessIfNotMemoized = accessIfNotMemoizedNone; // Reset to ensure values referred to in the closure can be GC'ed
        return v;
    }

    @memo={expireAfter(hours=2), maximumSize(1000)}
    private &T access(loc l, datetime stamp) {
        return accessIfNotMemoized(l, stamp);
    }

    private datetime toStamp(loc l) {
        return lastModified(l);
    }

    return FileCache::files(FileCache_write, FileCache_writeWithWriter, FileCache_read, FileCache_readWithReader);
}
