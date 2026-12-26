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
module lang::rascalcore::check::BasicRascalConfig

/*
    Basic configuration information as required by TypePal, including IdRole, PathRole, ScopeRole, DefInfo and the like.
    The checker itself is configure in RascalConfig.
*/

import lang::rascal::\syntax::Rascal;
import lang::rascalcore::compile::CompileTimeError;
import Location;
import util::SemVer;
import String;

extend analysis::typepal::TypePal;

data IdRole
    = moduleId()
    | functionId()
    | formalId()
    | keywordFormalId()
    | nestedFormalId()
    | patternVariableId()
    | moduleVariableId()
    | fieldId()
    | keywordFieldId()
    | labelId()
    | constructorId()
    | productionId()
    | dataId()
    | aliasId()
    | annoId()
    | nonterminalId()
    | lexicalId()
    | layoutId()
    | keywordId()
    | typeVarId()
    ;

public set[IdRole] baseSyntaxRoles = {nonterminalId(), lexicalId(), layoutId(), keywordId()};
public set[IdRole] syntaxRoles = {aliasId()} + baseSyntaxRoles;
public set[IdRole] dataOrSyntaxRoles = {dataId()} + syntaxRoles;
public set[IdRole] dataRoles = {aliasId(), dataId()};
public set[IdRole] outerFormalRoles = {formalId(), keywordFormalId()};
public set[IdRole] positionalFormalRoles = {formalId(), nestedFormalId()};
public set[IdRole] formalRoles = outerFormalRoles + {nestedFormalId()};
public set[IdRole] localVariableRoles = formalRoles + {variableId(), patternVariableId()};
public set[IdRole] variableRoles = localVariableRoles + { moduleVariableId() };
public set[IdRole] inferrableRoles = variableRoles;
public set[IdRole] keepInTModelRoles = dataOrSyntaxRoles + { moduleId(), constructorId(), functionId(),
                                                             fieldId(), keywordFieldId(), annoId(),
                                                             moduleVariableId(), productionId()
                                                           };
public set[IdRole] assignableRoles = variableRoles;

set[IdRole] variableOrAliasRoles = variableRoles + {aliasId()};
set[IdRole] functionRoles = {functionId(), constructorId(), productionId()};
set[IdRole] variableOrFunctionRoles = variableRoles + functionRoles;
set[IdRole] variableAliasOrFunctionRoles = variableOrAliasRoles + functionRoles;

// For each IdRole give a set of forbidden overloads with other IdRoles 
// Not listed here or empty forbids: all overloads are allowed
public map[IdRole, set[IdRole]] forbiddenIdRoleOverloading =
    (functionId():          variableRoles, 
     constructorId():       variableRoles - {moduleVariableId(), productionId()},
     productionId():        variableRoles - {moduleVariableId(), constructorId()},
     variableId():          variableOrFunctionRoles,
     moduleVariableId():    variableOrFunctionRoles - {constructorId(), productionId()},
     formalId():            variableOrFunctionRoles - {nestedFormalId()},
     nestedFormalId():      variableOrFunctionRoles - {formalId(), nestedFormalId()},
     keywordFormalId():     variableOrFunctionRoles,
     patternVariableId():   variableOrFunctionRoles,

     nonterminalId():       baseSyntaxRoles - nonterminalId(),
     lexicalId():           baseSyntaxRoles - lexicalId(),
     layoutId():            baseSyntaxRoles - layoutId(),
     keywordId():           baseSyntaxRoles - keywordId(),

     fieldId():             { },
     keywordFieldId():      { },
     dataId():              { },
     
     aliasId():             {aliasId()},
     typeVarId():           { },
     annoId():              { }
    );

data PathRole
    = importPath()
    | extendPath()
    ;

data ScopeRole
    = //moduleScope()
     functionScope()
    //| conditionalScope()
    | replacementScope()
    | visitOrSwitchScope()
    //| boolScope()
    | loopScope()
    | orScope()
    ;

data Vis
    = publicVis()
    | privateVis()
    | defaultVis()
    ;

data Modifier
    = javaModifier()
    | testModifier()
    | defaultModifier()
    ;

// Visibility information
data DefInfo(Vis vis = publicVis());

data DefInfo(bool canFail = false);

data DefInfo(map[str,str] tags = ());

// Function modifiers
data DefInfo(list[str] modifiers = []);

// Function md5Hash of source
data DefInfo(str md5 = "");

// Common Keyword fields for ADTs
data DefInfo(list[KeywordFormal] commonKeywordFields = []);

// Maintain allow before use: where variables may be used left (before) their definition
public str key_allow_use_before_def = "allow_use_before_def";

void storeAllowUseBeforeDef(Tree container, Tree allowedPart, Collector c){
    c.push(key_allow_use_before_def, <getLoc(container), getLoc(allowedPart)>);
}

void storeAllowUseBeforeDef(Tree container, list[Tree] allowedParts, Collector c){
    c.push(key_allow_use_before_def, <getLoc(container), cover([getLoc(allowed) | allowed <- allowedParts])>);
}

public str key_disallow_use_of_def = "disallow_use_of_def";

void storeDisallowUseOfDef(Tree def, Tree disallowedUseTree, Collector c)
    = storeDisallowUseOfDef(def, getLoc(disallowedUseTree), c);

void storeDisallowUseOfDef(Tree def, loc disallowedUseRange, Collector c) {
    c.push(key_disallow_use_of_def, <getLoc(def), disallowedUseRange>);
}

// The constructor declarations (variants) that have been encountered. All fields of the constructors in one data declaration
// are defined in the scope of that declaration, but in default expressions a field is only visible in its own constructor.
public str key_variants = "variants";

void storeVariant(Tree variant, Collector c){
    c.push(key_variants, getLoc(variant));
}

public str key_bom = "bill_of_materials";
public str key_current_module = "current_module";
public str key_pathconfig = "pathconfig";
public str key_grammar = "grammar";
public str key_ADTs = "ADTs";
public str key_common_keyword_fields = "CommonKeywordFields";

private str MD5_CONTRIB_SEPARATOR = "@";
private map[str, str] MD5_ESCAPES = (MD5_CONTRIB_SEPARATOR: "\\<MD5_CONTRIB_SEPARATOR>");

@synopsis{Hash a variable number of contributing values (MD5).}
str normalizedMD5Hash(value contribs...)
    = md5Hash(removeWhitespace(intercalate(MD5_CONTRIB_SEPARATOR, [escape("<c>", MD5_ESCAPES) | c <- contribs])));

bool isValidRascalTplVersion(str version)
    = equalVersion(version, currentRascalTplVersion);

void validateRascalTplVersion(TModel tm, loc tpl) throws RascalTplVersionError {
    str version = tm.rascalTplVersion;
    if (!isValidRascalTplVersion(version)) {
        str moduleName = tm.modelName;
        str txt = "outdated Rascal TPL version <version> (required: <getCurrentRascalTplVersion()>; please update the `rascal` dependency in `pom.xml` to version <getMinimumRascalVersion()> or higher, and clear the `target` folder)";
        throw RascalTplVersionError(moduleName, tpl, version, txt);
    }
}

str getCurrentRascalTplVersion() = currentRascalTplVersion;
str getMinimumRascalVersion() = minimumRascalVersion;

str currentRascalTplVersion = "3.0.0";
str minimumRascalVersion = "0.42.2";

data TModel (
    str rascalTplVersion = "3.0.0"
);

// Define alias for TypePalConfig

alias RascalCompilerConfig = TypePalConfig;

// Add keyword parameters to a TypePalConfig to represent compiler settings
// Also see lang::rascalcore::check::RascalConfig

data TypePalConfig(
    str rascalTplVersion            = getCurrentRascalTplVersion(),

    // Control message level
    bool warnUnused                 = true,
    bool warnUnusedFormals          = true,
    bool warnUnusedVariables        = true,
    bool warnUnusedPatternFormals   = true,
    bool infoModuleChecked          = false,

    bool errorsAsWarnings           = false,
    bool warningsAsErrors           = false,

    loc reloc                       = |noreloc:///|,// Unused

    // Debugging options
    bool verbose                    = true,         // for each compiled module, module name and compilation time
    bool logImports                 = false,        // log all imported files
    bool logWrittenFiles            = false,        // log all files written by compiler
    bool logPathConfig              = false,        // log PathConfig that is used

    // Code generation options
    bool optimizeVisit              = true,         // Options for compiler developer
    bool enableAsserts              = true,
    loc license                     = |unknown:///| // License header for generated code
);
