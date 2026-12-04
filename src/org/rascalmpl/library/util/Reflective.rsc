@license{
  Copyright (c) 2009-2015 CWI
  All rights reserved. This program and the accompanying materials
  are made available under the terms of the Eclipse Public License v1.0
  which accompanies this distribution, and is available at
  http://www.eclipse.org/legal/epl-v10.html
}
@contributor{Jurgen J. Vinju - Jurgen.Vinju@cwi.nl - CWI}
@contributor{Tijs van der Storm - Tijs.van.der.Storm@cwi.nl}
@contributor{Mark Hills - Mark.Hills@cwi.nl (CWI)}
@contributor{Paul Klint - Paul.Klint@cwi.nl (CWI)}
@bootstrapParser
module util::Reflective

extend util::PathConfig;

import IO;
import List;
import ParseTree;
import String;
import util::FileSystem;
import Message;

import lang::rascal::\syntax::Rascal;
import lang::manifest::IO;
import lang::json::IO;

@synopsis{Returns the system-dependent line separator string}
@javaClass{org.rascalmpl.library.util.Reflective}
public java str getLineSeparator();

@javaClass{org.rascalmpl.library.util.Reflective}
public java lrel[str result, str out, str err] evalCommands(list[str] command, loc org);

@synopsis{Just parse a module at a given location without any further processing (i.e., fragment parsing) or side-effects (e.g. module loading)}
public lang::rascal::\syntax::Rascal::Module parseModule(loc location) = parseModuleWithSpaces(location).top;

@synopsis{Parse a module (including surrounding spaces) at a given location without any further processing (i.e., fragment parsing) or side-effects (e.g. module loading)}
@javaClass{org.rascalmpl.library.util.Reflective}
public java start[Module] parseModuleWithSpaces(loc location);

data RascalConfigMode
    = compiler()
    | interpreter()
    | interpreterExternal()
    ;

@synopsis{Makes the location of a jar file explicit, based on the project name}
@description{
The classpath of the current JVM is searched and jar files are searched that contain
META-INF/MANIFEST.MF file that match the given `projectName`.
}
@benefits{
* This is typically used to link bootstrap libraries such as rascal.jar and rascal-lsp.jar
into testing ((PathConfig))s.
* The classpath is not used implicitly in this way, but rather explicitly. This helps
in making configuration issues tractable.
* The resulting `loc` value can be used to configure a ((PathConfig)) instance directly.
}
@javaClass{org.rascalmpl.library.util.Reflective}
java loc resolveProjectOnClasspath(str projectName);

@javaClass{org.rascalmpl.library.util.Reflective}
@synopsis{Search a module name in the interpreter's search path}
@description{
This exists to help debugging interactive loading and reloading of Rascal modules
by the REPL and the interpreter. It does not work in a compiled context.
}
@pitfalls{
This is internal information for the interpreter and should not be used by client code.
Only for debugging purposes of the interpreter and the REPL.
}
java loc resolveModuleOnCurrentInterpreterSearchPath(str moduleName);

@synopsis{Makes the location of the currently running rascal jar explicit.}
loc resolvedCurrentRascalJar() = resolveProjectOnClasspath("rascal");

loc metafile(loc l) = l + "META-INF/RASCAL.MF";

@javaClass{org.rascalmpl.library.util.Reflective}
public java PathConfig getProjectPathConfig(loc projectRoot, RascalConfigMode mode = compiler());

@synopsis{Is the current Rascal code executed by the compiler or the interpreter?}
@javaClass{org.rascalmpl.library.util.Reflective}
public java bool inCompiledMode();

@synopsis{Give a textual diff between two values.}
@javaClass{org.rascalmpl.library.util.Reflective}
public java str diff(value old, value new);

@synopsis{Compute a fingerprint of a value for the benefit of the compiler and the compiler runtime}
@javaClass{org.rascalmpl.library.util.Reflective}
public java int getFingerprint(value val, bool concretePatterns);

@synopsis{Compute a fingerprint of a value and arity modifier for the benefit of the compiler and the compiler runtime}
@javaClass{org.rascalmpl.library.util.Reflective}
public java int getFingerprint(value val, int arity, bool concretePatterns);

@synopsis{Compute a fingerprint of a complete node for the benefit of the compiler and the compiler runtime}
@javaClass{org.rascalmpl.library.util.Reflective}
public java int getFingerprintNode(node nd);

@synopsis{Get the internal hash code of a value. For the benefit of debugging the Rascal implementation.}
@description{
This function is useless for Rascal programmer's as it is a part of the under-the-hood implementation of values.
You can use a value directly as a lookup key. The internal data-structures probably use this hashCode for
optimal lookups in `O(log(size))`. 

We use this function to diagnose possible performance issues caused by hash collisions.
}
@javaClass{org.rascalmpl.library.util.Reflective}
public java int getHashCode(value v);

@synopsis{Throw a raw Java NullPointerException, to help simulate an unexpected exception in test scenarios}
@javaClass{org.rascalmpl.library.util.Reflective}
java void throwNullPointerException();

@synopsis{Return a list of all Rascal reserved identifiers (a.k.a. keywords)}
set[str] getRascalReservedIdentifiers() = { n | /lit(n) := #RascalKeywords.definitions[keywords("RascalKeywords")]};
    
@javaClass{org.rascalmpl.library.util.Reflective}
java str getRascalVersion();   

@synopsis{Create a folder structure for an empty Rascal project with Maven support}
void newRascalProject(loc folder, str group="org.rascalmpl", str version="0.1.0-SNAPSHOT") {
    if (exists(folder)) {
        throw "<folder> exists already. Please provide an non-existing and empty folder name";
    }
    str name = folder.file;

    if (/[^a-z0-9\-_]/ := name) {
        throw "Folder <name> should have only lowercase characters, digits and dashes from [a-z0-9\\-]";
    }
    
    
    newRascalPomFile(folder, name=name, group=group, version=version);
    newRascalMfFile(folder, name=name);
    newRascalVsCodeSettings(folder);
    
    mkDirectory(folder + "src/main/rascal");
    writeFile((folder + "src/main/rascal") + "Main.rsc", emptyModule());
}

private loc pomFile(loc folder) = folder + "pom.xml";

private str emptyModule() = "module Main
                            '
                            'import IO;
                            '
                            'int main(int testArgument=0) {
                            '    println(\"argument: \<testArgument\>\");
                            '    return testArgument;
                            '}
                            '";

private str rascalMF(str name) 
  = "Manifest-Version: 0.0.1
    'Project-Name: <name>
    'Source: src/main/rascal
    '
    '";

@synopsis{Create a new META-INF/RASCAL.MF file.}
@description{
The `folder` parameter should point to the root of a project folder.
The name of the project will be derived from the name of that folder
and a META-INF/RASCAL.MF file will be generated and written.

The folder is created if it does not exist already.
}
void newRascalMfFile(loc folder, str name=folder.file) {
    mkDirectory(metafile(folder).parent);
    writeFile(metafile(folder), rascalMF(name));
}

@synopsis{Create a new pom.xml for a Rascal project}
@description{
The `folder` parameter should point to the root of a project folder.
The name of the project will be derived from the name of that folder
and a pom.xml file will be generated and written.  

The folder is created if it does not exist already.
}
void newRascalPomFile(loc folder, str name=folder.file, str group="org.rascalmpl", str version="0.1.0-SNAPSHOT", str rascalSrcRoot="src/main/rascal") {
    mkDirectory(folder);
    writeFile(pomFile(folder), pomXml(name, group, version, rascalSrcRoot));
} 

private str pomXml(str name, str group, str version, str rascalSrcRoot)
  = "\<?xml version=\"1.0\" encoding=\"UTF-8\"?\>
    '\<project xmlns=\"http://maven.apache.org/POM/4.0.0\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\"
    '  xsi:schemaLocation=\"http://maven.apache.org/POM/4.0.0 http://maven.apache.org/xsd/maven-4.0.0.xsd\"\>
    '  \<modelVersion\>4.0.0\</modelVersion\>
    '
    '  \<groupId\><group>\</groupId\>
    '  \<artifactId\><name>\</artifactId\>
    '  \<version\><version>\</version\>
    '
    '  \<properties\>
    '    \<project.build.sourceEncoding\>UTF-8\</project.build.sourceEncoding\>
    '  \</properties\>
    '
    '  \<repositories\>
    '    \<repository\>
    '        \<id\>usethesource\</id\>
    '        \<url\>https://releases.usethesource.io/maven/\</url\>
    '    \</repository\>
    '  \</repositories\>
    '
    '  \<pluginRepositories\>
    '    \<pluginRepository\>
    '       \<id\>usethesource\</id\>
    '       \<url\>https://releases.usethesource.io/maven/\</url\>
    '    \</pluginRepository\>
    '  \</pluginRepositories\>
    '
    '  \<dependencies\>
    '    \<dependency\>
    '      \<groupId\>org.rascalmpl\</groupId\>
    '      \<artifactId\>rascal\</artifactId\>
    '      \<version\><getRascalVersion()>\</version\>
    '    \</dependency\>
    '  \</dependencies\>
    '
    '  \<build\>
    '    \<plugins\>
    '      \<plugin\>
    '        \<groupId\>org.apache.maven.plugins\</groupId\>
    '        \<artifactId\>maven-compiler-plugin\</artifactId\>
    '        \<version\>3.8.0\</version\>
    '        \<configuration\>
    '          \<compilerArgument\>-parameters\</compilerArgument\> 
    '          \<release\>11\</release\>
    '        \</configuration\>
    '      \</plugin\>
    '      \<plugin\>
    '        \<groupId\>org.rascalmpl\</groupId\>
    '        \<artifactId\>rascal-maven-plugin\</artifactId\>
    '        \<version\><getRascalMavenPluginVersion()>\</version\>
    '        \<configuration\>
    '          \<errorsAsWarnings\>true\</errorsAsWarnings\>
    '          \<bin\>${project.build.outputDirectory}\</bin\>
    '          \<srcs\>
    '            \<src\>${project.basedir}/<rascalSrcRoot>\</src\>
    '          \</srcs\>
    '        \</configuration\>
    '        \<executions\>
    '          \<execution\>
    '            \<id\>default-compile\</id\>
    '            \<phase\>compile\</phase\>
    '            \<goals\>
    '              \<goal\>compile\</goal\>
    '            \</goals\>
    '          \</execution\>
    '        \</executions\>
    '      \</plugin\>
    '    \</plugins\>
    '  \</build\>
    '\</project\>
    ";

private str getRascalMavenPluginVersion() {
    try { // Best-effort attempt to get the latest version
        if (str s := readJSON(#map[str, value], |https://api.github.com/repos/usethesource/rascal-maven-plugin/releases/latest|)["tag_name"], /v<version:[0-9]+\.[0-9]+\.[0-9]+>/ := s) {
            return version;
        }
    } catch _: ;
    return "0.31.0"; // 2 March 2026
}

private str vscodeSettings() = "{
                               '    \"search.exclude\": {
                               '        \"/target/\": true,
                               '    },
                               '}";

private loc vscodeFolder(loc folder) = folder + ".vscode";
private loc vscodeSettingsFile(loc folder) = vscodeFolder(folder) + "settings.json";

@synopsis{Create a `.vscode` folder for a Rascal project}
@description{
The `folder` parameter should point to the root of a project folder.
A `.vscode` folder will be generated and written.

The project folder is created if it does not exist already.
}
void newRascalVsCodeSettings(loc folder) {
    mkDirectory(vscodeFolder(folder));
    writeFile(vscodeSettingsFile(folder), vscodeSettings());
}
