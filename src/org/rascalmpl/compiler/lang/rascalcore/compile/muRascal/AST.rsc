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
module lang::rascalcore::compile::muRascal::AST

import Message;
import List;
import Set;
import String;
import Node;
import ParseTree;
import IO;

import lang::rascalcore::check::ATypeBase;

extend lang::rascalcore::check::ATypeUtils;
import lang::rascalcore::check::LogicalLocations;

/*
 * Abstract syntax for muRascal.
 * 
 * Position in the compiler pipeline: Rascal -> muRascal -> Rascal2Java
 */

// All information related to one Rascal module

public data MuModule =											
              muModule(str name, 
              		   map[str,str] tags,
                       set[Message] messages,
                       list[str] imports,
                       list[str] extends,
              		   set[AType] ADTs, 
              		   set[AType] constructors,
                       list[MuFunction] functions, 
                       list[MuModuleVar] module_variables, 
                       list[MuExp] initialization,
                       map[AType, map[str,AType]] commonKeywordFields,
                       AGrammar grammar,
                       loc src)
            ;
            
MuModule errorMuModule(str name, set[Message] messages, loc src) = muModule(name, (), messages, [], [], {}, {}, [], [], [], (), grammar({}, ()), src);
          
// All information related to a function declaration. This can be a top-level
// function, or a nested or anomyous function inside a top level function. 
         
public data MuFunction =					
                muFunction(str name,                        // Function name as in source text
                           FUNID funId,                     // Logical location of function
                           AType ftype,                     // Function type
                           list[MuExp] formals,             // List of muVar's representing the positional formals described by the function type
                           list[MuExp] extendedFormalVars,  // List of muVar's representing all nested formals (as occur in patterns)
                           lrel[str name, AType atype, MuExp defaultExp] kwpDefaults, 
                           loc scopeIn,                     // Name of current scope (concatenion of surrounding unique function names)
                           bool isVarArgs,                  // Has it variable arguments?
                           bool isPublic,                   // Is it public?
                           bool isMemo,                     // Is it a memo function?
                           set[MuExp] externalRefs,         // References to variables in outer scope (including keyword parameters)
                           set[MuExp] localRefs,            // references to local variables from visits
                           loc src,                         // Source code of this function
                           list[str] modifiers,
                           map[str,str] tags,
                           MuExp body                       // The function body
                           )
           ;
          
// A global (module level) variable.
          
public data MuModuleVar =
            muModuleVar(AType atype, str name)
          ;

// Kind of temporary variables introduced by the compiler

data NativeKind
    = nativeInt()
    | nativeBool()
    | nativeListWriter()
    | nativeSetWriter()
    | nativeMapWriter()
    | nativeMatcher()
    | nativeStrWriter()
    | nativeDescendantIterator()
    | nativeTemplate()
    | nativeException()
    | nativeGuardedIValue()
    | nativeITree()
    ;
    
MuExp muTmpInt(str name, loc fuid)                  = muTmpNative(name, fuid, nativeInt());
MuExp muTmpBool(str name, loc fuid)                 = muTmpNative(name, fuid, nativeBool());
MuExp muTmpListWriter(str name, loc fuid)           = muTmpNative(name, fuid, nativeListWriter());
MuExp muTmpSetWriter(str name, loc fuid)            = muTmpNative(name, fuid, nativeSetWriter());
MuExp muTmpMapWriter(str name, loc fuid)            = muTmpNative(name, fuid, nativeMapWriter());
MuExp muTmpMatcher(str name, loc fuid)              = muTmpNative(name, fuid, nativeMatcher());
MuExp muTmpStrWriter(str name, loc fuid)            = muTmpNative(name, fuid, nativeStrWriter());
MuExp muTmpDescendantIterator(str name, loc fuid)   = muTmpNative(name, fuid, nativeDescendantIterator());
MuExp muTmpTemplate(str name, loc fuid)             = muTmpNative(name, fuid, nativeTemplate());
MuExp muTmpException(str name, loc fuid)            = muTmpNative(name, fuid, nativeException());
MuExp muTmpGuardedIValue(str name, loc fuid)        = muTmpNative(name, fuid, nativeGuardedIValue());
MuExp muTmpITree(str name, loc fuid)                = muTmpNative(name, fuid, nativeITree());

    
// All executable Rascal code is translated to the following muExps.
// Be aware that the maps producesNativeBool, producesNativeInt*, etc. have to be in sync with the following MuExps
          
public data MuExp = 
            muCon(value c)                                      // Rascal Constant: an arbitrary IValue
          | muNoValue()                                         // Absent value in optional construct
          | muATypeCon(AType atype, map[AType,set[AType]] defs) // AType as constant
          
          | muComment(str text)                                 // Add comment to code
          | muFun(loc uid, AType atype)                         // Non-overloaded Rascal function
           
          | muOFun(list[loc] uids, AType atype)                 // Possibly overloaded Rascal function
          
          | muConstr(AType ctype) 					        	// Constructor
          
          | muComposedFun(MuExp left, MuExp right, AType leftType, AType rightType, AType resultType)
          
          	// Variables and temporaries
          | muVar(str name, loc fuid, int pos, AType atype, IdRole idRole) // Variable: retrieve its value
          | muTmpIValue(str name, loc fuid, AType atype)	    // Temporary variable introduced by compiler
          | muTmpNative(str name, loc fuid, NativeKind nkind)   // Temporary variable introduced by compiler
             
          | muVarKwp(str name, loc fuid, AType atype)           // Keyword parameter
          
          // Call and return    		
          
          | muOCall(MuExp fun, AType atype, list[MuExp] args, lrel[str kwpName, MuExp exp] kwargs, loc src)       
                                                                // Call an overloaded declared *Rascal function 
                                                                // Compose fun1 o fun2, i.e., compute fun1(fun2(args))
          | muPrim(str name, AType result, list[AType] details, list[MuExp] exps, loc src)	 // Call a Rascal primitive, defined in Primitives
           
          | muCallJava(str name, str class, AType funType,
          			   list[MuExp] args, FUNID enclosingFun)		// Call a Java method in given class
 
          | muReturn0()											// Return from a function without value
          | muReturn1(AType result, MuExp exp)			        // Return from a function with value with given type
          
          | muReturn0FromVisit()                                // Return from visit without value
          | muReturn1FromVisit(AType result, MuExp exp)         // Return from visit with value with given type
          
          | muFilterReturn()									// Return for filter statement
          | muFailReturn(AType funType)                         // Failure from function body
          
          | muCheckMemo(AType funType, list[MuExp] args, MuExp body)
          | muMemoReturn0(AType funtype, list[MuExp] args)
          | muMemoReturn1(AType funtype, list[MuExp] args, MuExp functionResult)
               
          // Keyword parameters of functions             
          | muKwpActuals(lrel[str kwpName, MuExp exp] kwpActuals)
                                                                // Build map of actual keyword parameters
          | muKwpMap(lrel[str kwName, AType atype, MuExp defaultExp] defaults)  
          
          | muIsVarKwpDefined(MuExp var)
          | muIsKwpConstructorDefined(MuExp var, str kwpName)
          
          | muGetKwFieldFromConstructor(AType resultType, MuExp var, str fieldName)
          | muGetFieldFromConstructor(AType resultType, AType consType, MuExp var, str fieldName)
          | muTreeGetProduction(MuExp tree)
          | muTreeIsProductionEqual(MuExp tree, MuExp production)
          | muTreeGetArgs(MuExp tree)
          | muGetKwp(MuExp var, AType atype, str kwpName, str moduleName)   // moduleName: module that declares the keyword field ("" if unknown)
          | muHasKwp(MuExp var, str kwpName)
          
          | muInsert(AType atype, MuExp exp)				    // Insert statement
              
          // Get and assign values
          
          | muAssign(MuExp var, MuExp exp)                      // Assign a value to a variable
          | muVarInit(MuExp var, MuExp exp)                     // Introduce variable and assign a value to it
          | muConInit(MuExp var, MuExp exp)                     // Create a constant
          | muVarDecl(MuExp var)                                // Introduce a variable
          
          | muGetAnno(MuExp exp, AType resultType, str annoName)
          | muGuardedGetAnno(MuExp exp, AType resultType, str annoName)
          
          // Fields of data constructors
          | muGetField(AType resultType, AType baseType, MuExp baseExp, str fieldName)
          | muGuardedGetField(AType resultType, AType baseType, MuExp baseExp, str fieldName)
          | muGetKwField(AType resultType, AType consType, MuExp exp, str fieldName, str moduleName)
          | muGuardedGetKwField(AType resultType, AType consType, MuExp exp, str fieldName, str moduleName)

          | muSetField(AType resultType, AType baseType, MuExp baseExp, value fieldIdentity, MuExp repl)    /* order */
          
          // Conditionals and iterations
                    														
          | muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart)// If-then-else statement
          | muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart) // conditional expression
        
          | muIf(MuExp cond, MuExp thenPart)
          						 
          | muWhileDo(str label, MuExp cond, MuExp body)	    // While-Do expression with break/continue label
          | muDoWhile(str label, MuExp body, MuExp cond)
          | muBreak(str label)                                  // Break statement
          | muContinue(str label)                               // Continue statement
                  
          | muForAll(str label, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont)
          | muForRange(str label, MuExp var, MuExp first, MuExp second, MuExp last, MuExp body, MuExp falseCont)
          | muForRangeInt(str label, MuExp var, int ifirst, int istep, MuExp last, MuExp body, MuExp falseCont)
         
          // Backtracking
                                                                // Enter a backtracking scope
          | muExists(str btscope, MuExp exp)                    // One execution of exp succeeds
 
          | muSucceed(str btscope, str comment="")              // Succeed in current backtracking scope
          | muFail(str label, str comment="")                   // Fail in current backtracking scope                      
          
          //  Visit
          | muVisit(str visitName, MuExp subject, list[MuCase] cases, MuExp defaultExp, VisitDescriptor vdescriptor)
          | muDescendantMatchIterator(MuExp subject, DescendantDescriptor descriptor)
          | muSucceedVisitCase(str visitName)                   // Marks a success exit point of a visit case
        
          // Switch
          | muSwitch(str switchName, MuExp exp, list[MuCase] cases, MuExp defaultExp, bool useConcreteFingerprint)		// switch over cases for specific value
          
          | muFailCase(str switchName)                          // Marks the failure exit point of a switch or visit case
          | muSucceedSwitchCase(str switchName)                 // Marks a success exit point of a switch case
                 
           // Multi-expressions
          | muBlock(list[MuExp] exps)                           // A list of expressions that does not deliver a value
          | muValueBlock(AType result, list[MuExp] exps)  	    // A list of expressions, only last value remains
                                                             
          // Exceptions
          
          | muThrow(MuExp exp, loc src)
          | muTry(MuExp exp, MuCatch \catch, MuExp \finally)
          
          // Auxiliary operations used in generated code
          
          | muReturnFirstSucceeds(list[str] formals, list[MuExp] exps) // return first exp that does not generate CallFailed
          
          // Various tests
          | muRequireNonNegativeBound(MuExp bnd)                // Abort if exp is false
          | muEqual(MuExp exp1, MuExp exp2)    
          | muMatch(MuExp exp1, MuExp exp2)                     // equal that ignores keyword parameters
          | muMatchAndBind(MuExp exp, AType tp)                 // match and bind type parameters
          | muValueIsComparableWithInstantiatedType(MuExp exp, AType tp)
          | muValueIsSubtypeOfInstantiatedType(MuExp exp, AType tp)
          | muValueIsNonVoidSubtypeOf(MuExp exp, AType tp)
          | muHasTypeAndArity(AType atype, int arity, MuExp exp)
          | muHasNameAndArity(AType atype, AType consType, MuExp nameExp, int arity, MuExp exp)
          | muValueIsSubtypeOf(MuExp exp, AType tp)
          | muValueIsComparable(MuExp exp, AType tp)
          | muValueIsSubtypeOfValue(MuExp exp2, MuExp exp1)
          | muIsDefinedValue(MuExp exp)
          | muGetDefinedValue(MuExp exp, AType tp)
          | muHasField(MuExp exp, AType tp, str fieldName, set[AType] consesWithField)
          | muIsInitialized(MuExp exp)
          
          // Operations on native integers
          | muIncNativeInt(MuExp var, MuExp inc)
          | muSubNativeInt(MuExp exp1, MuExp exp2)
          | muAddNativeInt(MuExp exp1, MuExp exp2)
          | muMulNativeInt(MuExp exp1, MuExp exp2)
          | muAbsNativeInt(MuExp exp)
          | muSize(MuExp exp, AType atype)
          | muEqualNativeInt(MuExp exp1, MuExp exp2)
          | muLessNativeInt(MuExp exp1, MuExp exp2)
          | muGreaterEqNativeInt(MuExp exp1, MuExp exp2)
          | muToNativeInt(MuExp exp)
          
          // Operations on native booleans
          | muAndNativeBool(MuExp exp1, MuExp exp2)
          | muNotNativeBool(MuExp exp)
        
          // Operations on lists
          | muSubscript(MuExp exp, AType atype, MuExp idx) /* order */ /* use the "logical" index that ignores potential whitespace, separators, etc. */
          | muIterSubscript(MuExp exp, AType atype, MuExp idx)  /* use the "physical" index that takes potential whitespace, separators, etc. into account */
          | muSubList(MuExp lst, MuExp from, MuExp len) /* order */
          | muConcreteSubList(MuExp lst, MuExp from, MuExp len, MuExp delta) /* order */
          | muConcreteListMatch(MuExp lst1, MuExp lst2, MuExp delta) // equal elements, ignores separators, layout and keyword parameters
          
          // Regular expressions
          | muRegExpCompile(MuExp regExp, MuExp subject)
          | muRegExpBegin(MuExp matcher)
          | muRegExpEnd(MuExp matcher)
          | muRegExpFind(MuExp matcher)
          | muRegExpSetRegion(MuExp matcher, int begin, int end)
          | muRegExpSetRegionInVisit(MuExp matcher)
          | muRegExpSetMatchedInVisit(MuExp matcher)
          | muStringSetMatchedInVisit(int end)
          | muRegExpGroup(MuExp matcher, int n)
          
          // String templates
          | muTemplate(str initial)
          | muTemplateBeginIndent(MuExp template, str indent)
          | muTemplateEndIndent(MuExp template, str unindent)
          | muTemplateAdd(MuExp template, AType atype, value val)
          | muTemplateClose(MuExp template)
          
          // Parse Trees
          | muTreeAppl(MuExp prod, list[MuExp] args, loc src)
          | muTreeAppl(MuExp prod, MuExp argList, loc src)
          | muTreeChar(int char)
          | muTreeUnparse(MuExp tree)
          | muTreeUnparseToLowerCase(MuExp tree)
          | muTreeListSize(MuExp exp, AType atype)
          
          // Type parameters
          | muTypeParameterMap(set[AType] parameters)
          ;
          
 data VisitDescriptor
    = visitDescriptor(bool direction, bool fixedpoint, bool progress, bool rebuild, DescendantDescriptor descendant)
    ;
    
data DescendantDescriptor
    = descendantDescriptor(bool useConcreteFingerprint, set[AType] reachable_atypes, set[AProduction] reachable_aprods, map[AType,AProduction] definitions)
    ;
    
data MuCatch = muCatch(MuExp thrown_as_exception, MuExp thrown, MuExp body);    

data MuCase = muCase(int fingerprint, MuExp exp);

// ==== Checks ================================================================

MuExp muVar(str name, loc fuid, int pos, AType atype, IdRole idRole){
    assert !isEmpty(name);
    if(atype.alabel?){
    u_atype = unsetRec(atype, "alabel");
    if(atype != u_atype)
        return muVar(name, fuid, pos, u_atype, idRole);
    }
    fail;
}

MuExp muVarKwp(str name, loc _fuid, AType _atype) {
    assert !isEmpty(name);
    fail;
}

// ==== Utilities =============================================================

bool isSameVar(MuExp x, MuExp y)
    = x is muVar && y is muVar && x.name == y.name && x.fuid == y.fuid && x.pos == y.pos;

// Is var one of the (extended) formals of fun?
bool isExtendedFormal(MuExp var, MuFunction fun)
    = muVar(str name, loc fuid, int pos, _, _) := var
      && any(muVar(str fname, loc ffuid, int fpos, _, _) <- fun.extendedFormalVars, fname == name, ffuid == fuid, fpos == pos);

bool isVarDeclaredInFun(MuExp var, MuFunction fun)
    = endsWith(var.fuid.path, fun.funId.path);
     
bool isSyntheticFunctionName(str name)
    = contains(name, "$");
    
bool isClosureName(str name)
    = findFirst(name, "$CLOSURE") >= 0;

bool isMainName("main") = true;
default bool isMainName(str _) = false;

bool isGlobalScope(loc l)
    = l.scheme == "global-scope";

bool isOuterScopeName(loc scope)
    = isGlobalScope(scope);
   
str getFunctionName(MuFunction fun){
    if(isOuterScopeName(fun.scopeIn)) return fun.name;
    if(isClosureName(fun.name)) return fun.name;
    return fun.funId.path;
}

bool isVarOrTmp(MuExp exp)
    = getName(exp) in {"muModuleVar", "muVar", "muTmpIValue", "muTmpNative"};

// Produces NativeBool
   
bool producesNativeBool(muPrim(str name, AType result, list[AType] details, list[MuExp] args, loc src)){
    if(name in {"is", "subset"}) return true;
    fail producesNativeBool;
}

bool producesNativeBool(muTmpNative(_,_,nativeBool()))
    = true;
    
bool producesNativeBool(muIfExp(MuExp cond, MuExp thenExp, MuExp elseExp))
    = producesNativeBool(thenExp) && producesNativeBool(elseExp);
    
default bool producesNativeBool(MuExp exp)
    = getName(exp) in {"muEqual", "muMatch", "muMatchAndBind", "muEqualNativeInt", "muIsVarKwpDefined", "muIsKwpConstructorDefined", "muHasKwp", "muHasTypeAndArity",
                  "muHasNameAndArity", "muValueIsSubtypeOf", "muValueIsComparable", "muValueIsComparableWithInstantiatedType", 
                  "muValueIsSubtypeOfInstantiatedType", "muValueIsNonVoidSubtypeOf", "muValueIsSubtypeOfValue", "muLessNativeInt", "muGreaterEqNativeInt", "muAndNativeBool", "muNotNativeBool",
                  "muRegExpFind",  "muIsDefinedValue", "muIsInitialized", "muHasField", "muTreeIsProductionEqual", "muConcreteListMatch"};

// Produces NativeInt

bool producesNativeInt(muTmpNative(_,_,nativeInt()))
    = true;
                     
default bool producesNativeInt(MuExp exp)
    = getName(exp) in {"muSize", "muTreeListSize", "muAddNativeInt", "muMulNativeInt", "muAbsNativeInt", "muSubNativeInt", "muToNativeInt", "muRegExpBegin", "muRegExpEnd"};
    
// Produces nativeStr

default bool producesNativeStr(MuExp exp)
    = getName(exp) in {"muTreeUnparse"};

// Produces NativeGuardedIValue

bool producesNativeGuardedIValue(muTmpNative(_,_,nativeGuardedIValue()))
    = true;   
 
bool producesNativeGuardedIValue(muPrim(str name, AType result, list[AType] details, list[MuExp] exps, loc src))
    = name in { "guarded_subscript", "guarded_field_project"};
   
// Produces NativeITree

bool producesNativeGuardedIValue(muTmpNative(_,_,nativeITree()))
    = true;

default bool producesNativeGuardedIValue(MuExp exp)
   = getName(exp) in {"muGuardedGetAnno", "muGuardedGetField", "muGuardedGetKwField"};
    
// Get the result type of a MuExp

AType getType(muCon(value v)) = symbol2atype(typeOf(v));
AType getType(muVar(str name, loc fuid, int pos, AType atype, IdRole idRole)) = atype;
AType getType(muTmpIValue(str name, loc fuid, AType atype)) = atype;
AType getType(muVarKwp(str name, loc fuid, AType atype)) = atype;
AType getType(muOCall(MuExp fun, AType atype, list[MuExp] args, lrel[str kwpName, MuExp exp] kwargs, loc src))
    = getResult(atype);                                                               
AType getType(muPrim(str name, AType result, list[AType] details, list[MuExp] exps, loc src)) 
    = result;
AType getType(muCallJava(str name, str class, AType funType, list[MuExp] args, loc enclosingFun)) =  getResult(funType); 
AType getType(muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart)) = alub(getType(thenPart), getType(elsePart));

AType getType(muGetKwFieldFromConstructor(AType resultType, MuExp var, str fieldName)) = resultType;
AType getType(muGetFieldFromConstructor(AType resultType, AType consType, MuExp var, str fieldName)) = resultType;
AType getType(muSubList(MuExp lst, MuExp from, MuExp len)) = getType(lst);
AType getType(muConcreteSubList(MuExp lst, MuExp from, MuExp len, MuExp delta)) = getType(lst);

AType getType(muGetField(AType resultType, AType baseType, MuExp baseExp, str fieldName)) = resultType;
AType getType(muGuardedGetField(AType resultType, AType baseType, MuExp baseExp, str fieldName)) = resultType;
AType getType(muGetKwField(AType resultType, AType consType, MuExp exp, str fieldName, str moduleName)) = resultType;
AType getType(muGuardedGetKwField(AType resultType, AType consType, MuExp exp, str fieldName, str moduleName)) = resultType;
AType getType(muSetField(AType resultType, AType baseTtype, MuExp baseExp, value fieldIdentity, MuExp repl)) = resultType;

AType getType(muTreeAppl(MuExp prod, list[MuExp] args, loc src)) = treeType;
AType getType(muTreeAppl(MuExp prod, MuExp argList, loc src)) = treeType;
AType getType(muTreeChar(int char)) = treeType;
          
AType getType(muTreeGetProduction(MuExp tree)) = treeType;
AType getType(muTreeGetArgs(MuExp tree)) = alist(treeType);
AType getType(muTreeUnparse(MuExp tree)) = astr();

AType getType(muValueBlock(AType result, list[MuExp] exps)) = result;

default AType getType(MuExp exp) =
    producesNativeBool(exp)
    ? abool() 
    : ( producesNativeInt(exp) 
      ? aint() 
      : (producesNativeStr(exp) ? astr() : avalue())
      );
         
// ==== Simplification rules ==================================================

// ---- exitViaReturn --------------------------------------------------------
// All control path end with a return

bool exitViaReturn(muReturn0()) 
    = true;
bool exitViaReturn(muReturn1(_, _)) 
    = true;
bool exitViaReturn(muFailReturn(_)) 
    = true;
bool exitViaReturn(muCheckMemo(_,_,_)) 
    = true;
bool exitViaReturn(muMemoReturn0(_,_)) 
    = true;
bool exitViaReturn(muMemoReturn1(_,_,_)) 
    = true;
 
bool exitViaReturn(me: muExists(str enter, MuExp exp))
    = noSequentialExit(me) && exitViaReturn(exp);  

bool exitViaReturn(muBlock([*exps1, exp2])) 
    = exitViaReturn(exp2);
    
bool exitViaReturn(muValueBlock(AType t, [*exps1, exp2])) 
    = exitViaReturn(exp2);
    
bool exitViaReturn(muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart))
    = exitViaReturn(thenPart) && exitViaReturn(elsePart);

bool exitViaReturn(muIf(MuExp cond, MuExp thenPart))
    = false;
        
bool exitViaReturn(muWhileDo(str label, muCon(true), MuExp body)){
    return exitViaReturn(body);
}    
bool exitViaReturn(muDoWhile(str label,  MuExp body, muCon(false)))
    = exitViaReturn(body);  

bool exitViaReturn(muForAll(str label, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont))
    =  exitViaReturn(body) && exitViaReturn(falseCont);

bool exitViaReturn(muForRange(str label, MuExp var, MuExp first, MuExp second, MuExp last, MuExp body, MuExp falseCont))
    =  exitViaReturn(body) && exitViaReturn(falseCont);

bool exitViaReturn(muForRangeInt(str label, MuExp var, int ifirst, int istep, MuExp last, MuExp body, MuExp falseCont))
    =  exitViaReturn(body) && exitViaReturn(falseCont);
            
// A case that does not match continues with the default
bool exitViaReturn(muSwitch(str label, _, list[MuCase] cases, MuExp defaultExp, _))
    = exitViaReturn(defaultExp) && !leavesSwitch(label, cases, defaultExp);

bool exitViaReturn(muVisit(_, _, _, _, _))    // see noSequentialExit
    = false;

bool exitViaReturn(muTry(MuExp exp, MuCatch \catch, MuExp \finally))
    = (exitViaReturn(exp) && exitViaReturn(\catch.body)) || exitViaReturn(\finally);

bool exitViaReturn(muThrow(MuExp exp, loc src))
    = true;
    
default bool exitViaReturn(MuExp exp)
    = false;
   
// ---- noSequentialExit ------------------------------------------------------
//
// An expression without sequential exit never continues with the code that follows it

bool hasSequentialExit(MuExp exp) = !noSequentialExit(exp);

bool noSequentialExit(muFail(_)) = true;
bool noSequentialExit(muSucceed(_)) = true;
bool noSequentialExit(muBreak(_)) = true;
bool noSequentialExit(muContinue(_)) = true;
bool noSequentialExit(muReturn0()) = true;
bool noSequentialExit(muReturn1(_, _)) = true;
bool noSequentialExit(muReturn0FromVisit()) = true;
bool noSequentialExit(muReturn1FromVisit(_, _)) = true;
bool noSequentialExit(muInsert(_, _)) = true;
bool noSequentialExit(muFailReturn(_)) = true;
bool noSequentialExit(muFilterReturn()) = true;     // filter statement always throws Filtered
bool noSequentialExit(muCheckMemo(_, _, _)) = true;
bool noSequentialExit(muMemoReturn0(_, _)) = true;
bool noSequentialExit(muMemoReturn1(_, _, _)) = true;
bool noSequentialExit(muThrow(_, _)) = true;

bool noSequentialExit(muExists(str enter, MuExp exp))
    = noFailOrSucceed(enter, exp) && noSequentialExit(exp);

bool noSequentialExit(muBlock([*_, MuExp exp]))
    = noSequentialExit(exp);

bool noSequentialExit(muValueBlock(_, [*_, MuExp exp]))
    = noSequentialExit(exp);

bool noSequentialExit(muIfElse(_, MuExp thenPart, MuExp elsePart))
    = noSequentialExit(thenPart) && noSequentialExit(elsePart);

bool noSequentialExit(muIfExp(_, MuExp thenPart, MuExp elsePart))
    = noSequentialExit(thenPart) && noSequentialExit(elsePart);

// The condition of a do loop is only reached when the body has a sequential exit or continues the loop

bool noSequentialExit(muDoWhile(str label, MuExp body, MuExp cond))
    = !leavesLoop(label, body) && (cond == muCon(true) || (noSequentialExit(body) && noFailOrSucceed(label, body)));

bool noSequentialExit(muWhileDo(str label, muCon(true), MuExp body))
    = !leavesLoop(label, body);

// The body of a for loop may be executed zero times

bool noSequentialExit(muForAll(str label, _, _, _, _, MuExp falseCont))
    = noFailOrSucceed(label, falseCont) && noSequentialExit(falseCont);

bool noSequentialExit(muForRange(str label, _, _, _, _, _, MuExp falseCont))
    = noFailOrSucceed(label, falseCont) && noSequentialExit(falseCont);

bool noSequentialExit(muForRangeInt(str label, _, _, _, _, _, MuExp falseCont))
    = noFailOrSucceed(label, falseCont) && noSequentialExit(falseCont);

bool noSequentialExit(muSwitch(str label, _, list[MuCase] cases, MuExp defaultExp, _))
    = all(c <- cases, noSequentialExit(c.exp)) && noSequentialExit(defaultExp) && !leavesSwitch(label, cases, defaultExp);

// A visit always continues with the code that follows it: a jump in one of its cases ends the visit function for
// one node. When a case returns or throws on behalf of the enclosing function, other nodes may match another case.
bool noSequentialExit(muVisit(_, _, _, _, _)) = false;

bool noSequentialExit(muTry(MuExp exp, MuCatch \catch, MuExp \finally))
    = (noSequentialExit(exp) && noSequentialExit(\catch.body)) || noSequentialExit(\finally);

default bool noSequentialExit(MuExp _) = false;

// Is there a jump to the code that follows the loop?
bool leavesLoop(str label, MuExp body)
    = /muBreak(label) := body || /muSucceed(label) := body;

// Is there a jump to the code that follows the switch?
bool leavesSwitch(str label, list[MuCase] cases, MuExp defaultExp)
    = /muSucceedSwitchCase(label) := cases || /muSucceedSwitchCase(label) := defaultExp
      || /muFailCase(label) := cases || /muFailCase(label) := defaultExp;

// Does the visit function always exit while handling a case, also when no case matches?
bool casesAlwaysExit(muVisit(str visitName, _, list[MuCase] cases, MuExp defaultExp, _))
    = noSequentialExit(defaultExp)
      && /muSucceedVisitCase(visitName) !:= cases && /muSucceedVisitCase(visitName) !:= defaultExp
      && /muFailCase(visitName) !:= cases && /muFailCase(visitName) !:= defaultExp;

// Does the visit always leave the enclosing function? An insert or fail only ends the visit function for one node.
bool alwaysLeavesFunction(MuExp visitExp)
    = casesAlwaysExit(visitExp) && !continuesVisit(visitExp.cases) && !continuesVisit(visitExp.defaultExp);

bool continuesVisit(value code){
    top-down-break visit(code){
        case muInsert(_, _): return true;
        case muFailReturn(_): return true;
        case muFilterReturn(): return true;
        case muVisit(_, _, _, _, _): ;    // skip nested visits
    }
    return false;
}

bool noFailOrSucceed(str enter, MuExp exp){
    visit(exp){
        case muFail(enter): return false;
        case muSucceed(enter): return false;
        case muContinue(enter): return false;
    }
    return true;
}

// ---- block -----------------------------------------------------------------

MuExp muBlock([MuExp exp]) = exp;

MuExp muBlock([ *MuExp pre, MuExp mid, *MuExp post]){
    switch(mid){
    case muBlock([*MuExp exps]):
        return muBlock([ *pre, *exps, *post ]);
    case muValueBlock(AType _, list[MuExp] elems):
        return muBlock([*pre, *elems, *post]);
    case muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart):
        return muBlock([*pre, muIfElse(cond, thenPart, elsePart), *post]);
    case muInsert(_, _):
         if(!isEmpty(post)){
            return muBlock([*pre, mid]);
         }
     default:
        if(!isEmpty(post) && noSequentialExit(mid)){
            return muBlock([*pre, mid]);
        }
    }
    fail;
}
// ---- muValueBlock ----------------------------------------------------------

MuExp muValueBlock(AType t, [MuExp exp]) = exp;
    
MuExp muValueBlock(AType t, [*MuExp pre, muBlock(list[MuExp] elems), *MuExp post, MuExp last])
    = muValueBlock(t, [*pre, *elems, *post, last]);
    
MuExp muValueBlock(AType t1, [*MuExp pre, muValueBlock(AType t2, list[MuExp] elems), *MuExp post, MuExp last])
    = muValueBlock(t2, [*pre, *elems, *post, last]);

MuExp muValueBlock(AType t1, [*MuExp pre, muReturn1(AType t2, MuExp exp)])
    = muBlock([*pre, muReturn1(t2, exp)]);
    
// ---- muReturn1 -------------------------------------------------------------

MuExp muReturn1(AType t1, muReturn1(AType t2, MuExp exp)) {
    return muReturn1(t2, exp);
}

MuExp muReturn1(AType t1, muCheckMemo(AType funtype, list[MuExp] args, MuExp body)){
    return muCheckMemo(funtype, args, body);
}
    
MuExp muReturn1(AType t1, muMemoReturn1(AType funtype, list[MuExp] args, MuExp functionResult)){
    return muMemoReturn1(funtype, args, functionResult);
}

MuExp muReturn1(AType t, muBlock([*MuExp exps, MuExp exp])){
     return muBlock([*exps, muReturn1(t, exp)]);
}    
MuExp muReturn1(AType t1, muValueBlock(AType t2, [*MuExp exps, MuExp exp])){
     return muBlock([ *exps, muReturn1(t1, exp) ]);
}    
MuExp muReturn1(AType t, muAssign(MuExp var, MuExp exp)){
    return muBlock([muAssign(var, exp), muReturn1(t, var)]);
}
    
MuExp muReturn1(AType t, muVarInit(MuExp var, MuExp exp)){
    return muBlock([muVarInit(var, exp), muReturn1(t, var)]);
}
     
MuExp muReturn1(AType t, muConInit(MuExp var, MuExp exp)){
    return muBlock([muConInit(var, exp), muReturn1(t, var)]);
}
    
MuExp muReturn1(AType t, muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart)){
    return muIfElse(cond, muReturn1(t, thenPart), muReturn1(t, elsePart));
}

MuExp muReturn1(AType t, muIf(MuExp cond, MuExp thenPart)){
    return  muIf(cond, muReturn1(t, thenPart));
}
    
MuExp muReturn1(AType t, muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart)){
    return muIfElse(cond,muReturn1(t, thenPart), muReturn1(t, elsePart));
}
    
MuExp muReturn1(AType t, muWhileDo(str label, MuExp cond, MuExp body)){
    return  addReturn(t, false, muWhileDo(label, cond, muReturn1(t, body)));
}
    
MuExp muReturn1(AType t, muForRange(str label, MuExp var, MuExp first, MuExp second, MuExp last, MuExp body, MuExp falseCont))
    = muForRange(label, var, first, second, last, succeed2return(body, label, t), succeedOrFail2return(falseCont, label, t));

MuExp muReturn1(AType t, muForRangeInt(str label, MuExp var, int ifirst, int istep, MuExp last, MuExp body, MuExp falseCont)){
    return muForRangeInt(label, var, ifirst, istep, last, succeed2return(body, label, t), succeedOrFail2return(falseCont, label, t));
}
              
MuExp muReturn1(AType t, fo: muForAll(str label, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont)){
    return muForAll(label, var, iterType, iterable, succeed2return(body, label , t), succeedOrFail2return(falseCont,  label , t));
} 

MuExp muReturn1(AType t, muSwitch(str label, MuExp exp, list[MuCase] cases, MuExp defaultExp, bool useConcreteFingerprint)){
    dflt = muReturn1(t, defaultExp);
    return muSwitch(label, exp, [muCase(c.fingerprint, muReturn1(t, c.exp)) | c <- cases], dflt, useConcreteFingerprint);
}
    
private MuExp addReturn(AType t, bool result, bl: muBlock([*exps, muReturn1(abool(), muCon(result))])) = bl;

private default MuExp addReturn(AType t, bool result, MuExp exp) {
    return muBlock([exp, (t == abool() || t == avalue()) ? muReturn1(abool(), muCon(result)) : muFailReturn(t)]);
}

MuExp succeedOrFail2return(MuExp exp, str entered, AType resultType){
    return
          top-down-break visit(exp) {         
                case muSucceed(entered):    insert muBlock([ muComment("succeedOrFail2return: muSucceed(<entered>)"), muReturn1(resultType, muCon(true))]);            
                case muFail(entered):       insert muBlock([ muComment("succeedOrFail2return mufail(<entered>)"), (resultType == abool() || resultType == avalue()) ? muReturn1(resultType, muCon(false)) : muFailReturn(resultType)]);                  
          }
}

MuExp succeed2return(MuExp exp, str entered, AType resultType){
    return
          top-down-break visit(exp) {         
                case muSucceed(entered):    insert muBlock([ muComment("succeed2return: muSucceed(<entered>)"), muReturn1(resultType, muCon(true))]);            
           }
}

MuExp removeDeadCode(MuExp exp)
    = removeDeadCode(exp, []);
    
MuExp removeDeadCode(MuExp exp, list[str] entered){
    return top-down-break visit(exp){
        case muBlock([*MuExp pre, MuExp exp2, *MuExp post]) => muBlock([*pre, exp2]) 
             when !isEmpty(post), 
                  noSequentialExit(exp2)
        case muExists(str enter1, MuExp exp1) => muExists(enter1, removeDeadCode(exp1, enter1 + entered))
        case muWhileDo(str enter1, MuExp cond, MuExp body) => muWhileDo(enter1, cond, removeDeadCode(body, enter1 + entered))
        case muSwitch(str label, MuExp exp, list[MuCase] cases, MuExp defaultExp, bool useConcreteFingerprint) =>
             muSwitch(label, exp, [muCase(c.fingerprint, removeDeadCode(c.exp, entered)) | c <- cases], removeDeadCode(defaultExp, entered), useConcreteFingerprint)
        case muForAll(str label, MuExp var, AType iterType, MuExp iterable, MuExp body, MuExp falseCont) => 
             muForAll(label, var, iterType, iterable, removeDeadCode(body, entered), removeDeadCode(falseCont, entered)) when label in entered
             
        case muForRange(str label, MuExp var, MuExp first, MuExp second, MuExp last, MuExp body, MuExp falseCont) =>
             muForRange(label, var, first, second, last, removeDeadCode(body, label + entered), falseCont) when label in entered
        case muForRangeInt(str label, MuExp var, int ifirst, int istep, MuExp last, MuExp body, MuExp falseCont) =>
             muForRangeInt(label, var, ifirst, istep, last, removeDeadCode(body, label + entered), falseCont) when label in entered    
    };
}

MuExp muReturn1(AType t, me:muExists(str btscope, MuExp exp)){
   ires = succeedOrFail2return(exp, btscope, t);
   res = muExists(btscope, ires);
   return noSequentialExit(res) ? res : muBlock([muComment("muReturn1/muExists"), addReturn(t, t == abool() || t == avalue(), res)]);
}

MuExp muReturn1(AType t, muSucceed(str btscope))
    = /*muReturn1(abool(), muCon(true)); */ muSucceed(btscope);
    

MuExp muReturn1(AType t, muFail(str btscope)){
    return /*muReturn1(abool(), muCon(false)); */ muFail(btscope);
}

MuExp muReturn1(AType t, muBreak(str btscope)){
    return muBreak(btscope);
}

MuExp muReturn1(AType t, muContinue(str btscope)){
    return muContinue(btscope);
}
     
MuExp muReturn1(AType t, mf: muFailCase(str switchName)){
    return mf;
}

MuExp muReturn1(AType t, muFailReturn(AType t)){
    return muFailReturn(t);
}
    
MuExp muReturn1(AType t, muTry(MuExp exp, MuCatch \catch, MuExp \finally)){
    return muTry(muReturn1(t, exp), \catch, \finally); // TODO try? finaly?
}
    
MuExp muReturn1(AType t, muThrow(MuExp exp, loc src)){
    return muThrow(exp, src);
}    

// ---- muFailReturn ----------------------------------------------------------

MuExp muFailReturn(AType t) 
    = muReturn1(abool(), muCon(false))
    when t == abool();
    
// ---- muConInit/muVarInit/muConInit -----------------------------------------

MuExp muAssign(MuExp var1, MuExp var2)
    = muBlock([])
      when (var2 has name && var1.name == var2.name && var2 has fuid && var1.fuid == var2.fuid && var2 has pos && var1.pos == var2.pos);

MuExp muAssign(MuExp var, muBlock([])) = muAssign(var, muNoValue());
MuExp muAssign(MuExp var1, b: muBreak(_)) = b;
MuExp muAssign(MuExp var1, c: muContinue(_)) = c;
MuExp muAssign(MuExp var1, muAssign(var2, MuExp exp)) = muBlock([muAssign(var1, exp), muAssign(var2, var1)]);

MuExp muVarInit(MuExp var1, muVarInit(var2, MuExp exp)) = muBlock([muVarInit(var1, exp), muVarInit(var2, var1)]);

// ----

MuExp muConInit(MuExp var, muBlock([*MuExp exps, MuExp exp]))
    = muBlock([*exps, muConInit(var, exp)]);

MuExp muVarInit(MuExp var, muBlock([*MuExp exps, MuExp exp]))
    = muBlock([*exps, muVarInit(var, exp)]);
    
MuExp muAssign(MuExp var, muBlock([*MuExp exps, MuExp exp]))
    = muBlock([*exps, muAssign(var, exp)]);
    
// ---- 
 
MuExp muConInit(MuExp var, muValueBlock(AType t, [*MuExp exps, MuExp exp]))
    = muBlock([*exps, muConInit(var, exp)]);
    
MuExp muVarInit(MuExp var, muValueBlock(AType t, [*MuExp exps, MuExp exp]))
    = muBlock([*exps, muVarInit(var, exp)]);
    
MuExp muAssign(MuExp var, muValueBlock(AType t, [*MuExp exps, MuExp exp]))
    = muBlock([*exps, muAssign(var, exp)]);

// ----

// Execute action just before each success of btscope
MuExp beforeSucceed(MuExp exp, str btscope, MuExp action)
    = visit(exp) { case muSucceed(btscope) => muBlock([action, muSucceed(btscope)]) };

MuExp muConInit(MuExp var, muForRangeInt(str label, MuExp loopVar, int ifirst, int istep, MuExp last, MuExp exp, MuExp falseCont))
    = muForRangeInt(label, loopVar, ifirst, istep, last, muAssign(var, exp), falseCont);    
    
MuExp muVarInit(MuExp var, muForRangeInt(str label, MuExp loopVar, int ifirst, int istep, MuExp last, MuExp exp, MuExp falseCont))
    = muForRangeInt(label, loopVar, ifirst, istep, last, muAssign(var, exp), falseCont);

MuExp muAssign(MuExp var, muForRangeInt(str label, MuExp loopVar, int ifirst, int istep, MuExp last, MuExp exp, MuExp falseCont)){
    return muForRangeInt(label, loopVar, ifirst, istep, last, muAssign(var, exp), falseCont);
}
// ----

MuExp muConInit(MuExp var, muWhileDo(str label, MuExp cond, MuExp body))
    = muBlock([muVarDecl(var), muWhileDo(label, cond, muAssign(var, body))]);
    
MuExp muVarInit(MuExp var, muWhileDo(str label, MuExp cond, MuExp body))
    = muBlock([muVarDecl(var), muWhileDo(label, cond, muAssign(var, body))]);

MuExp muAssign(MuExp var, muWhileDo(str label, MuExp cond, MuExp body))
    = muWhileDo(label, cond, muAssign(var, body));
    
// ----    

MuExp muConInit(MuExp var, muExists(str btscope, MuExp exp))
    = muBlock([muVarInit(var, muCon(false)), muExists(btscope, beforeSucceed(exp, btscope, muAssign(var, muCon(true))))]);
    
MuExp muVarInit(MuExp var, muExists(str btscope, MuExp exp))
    = muBlock([muVarInit(var, muCon(false)), muExists(btscope, beforeSucceed(exp, btscope, muAssign(var, muCon(true))))]);     
 
MuExp muAssign(MuExp var, me:muExists(str btscope, MuExp exp))
    = muBlock([muAssign(var, muCon(false)), muExists(btscope, beforeSucceed(exp, btscope, muAssign(var, muCon(true))))])
      when var is muTmpIValue || var is muTmpNative;  // exp may read any other variable

// ----

MuExp muConInit(MuExp var, muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart))
    = muBlock([muVarDecl(var), muIfExp(cond, muAssign(var, thenPart), muAssign(var, elsePart))]);

MuExp muVarInit(MuExp var, muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart))
    = muBlock([muVarDecl(var), muIfExp(cond, muAssign(var, thenPart), muAssign(var, elsePart))]);   

// ---- 

MuExp muConInit(MuExp var, muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart))
    =  muBlock([muVarDecl(var), muIfElse(cond, muAssign(var, thenPart), muAssign(var, elsePart))]);
    
MuExp muVarInit(MuExp var, muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart))
    =  muBlock([muVarDecl(var), muIfElse(cond, muAssign(var, thenPart), muAssign(var, elsePart))]);
    
MuExp muAssign(MuExp var, muIfElse(MuExp cond, MuExp thenPart, MuExp elsePart))
    =  muIfElse(cond, muAssign(var, thenPart), muAssign(var, elsePart));  
    
MuExp muAssign(MuExp var, muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart))
    =  muIfElse(cond, muAssign(var, thenPart), muAssign(var, elsePart));  

// ----

// An if without else delivers no value when its condition is false

MuExp muConInit(MuExp var, muIf(MuExp cond, MuExp thenPart))
    = muBlock([muVarDecl(var), muIfElse(cond, muAssign(var, thenPart), muAssign(var, muNoValue()))]);

MuExp muVarInit(MuExp var, muIf(MuExp cond, MuExp thenPart))
    = muBlock([muVarDecl(var), muIfElse(cond, muAssign(var, thenPart), muAssign(var, muNoValue()))]);

MuExp muAssign(MuExp var, muIf(MuExp cond, MuExp thenPart))
    = muIfElse(cond, muAssign(var, thenPart), muAssign(var, muNoValue()));

// ----

MuExp muConInit(MuExp var, muSucceed(str btscope))
    = muBlock([muConInit(var, muCon(true)), muSucceed(btscope)]);

MuExp muVarInit(MuExp var, muSucceed(str btscope))
    = muBlock([muVarInit(var, muCon(true)), muSucceed(btscope)]);   
    
MuExp muAssign(MuExp var, muSucceed(str btscope))
    = muBlock([muAssign(var, muCon(true)), muSucceed(btscope)]);

// ----

MuExp muAssign(MuExp var, muFail(btscope))
    = muBlock([muAssign(var, muCon(false))]);
    
// ---- muIf ------------------------------------------------------------------
    
MuExp muIf(muCon(true), MuExp thenPart) = thenPart;

MuExp muIf(muCon(false), MuExp thenPart) = muBlock([]);

MuExp muIf(muIfElse(cond, thenPart1, elsePart1), thenPart2)
    = muIfElse(cond, muBlock([thenPart1, thenPart2]), elsePart1);
    
MuExp muIf(muIf(cond, thenPart1), thenPart2)
    = muIf(cond, muBlock([thenPart1, thenPart2]));

MuExp muIf(muIfExp(cond, thenPart1, elsePart1), thenPart2)
    = muIfElse(cond, muIf(thenPart1, thenPart2), muIf(elsePart1, thenPart2));

MuExp muIf(muValueBlock(AType t, [*MuExp exps, MuExp exp]), MuExp thenPart)
    = muBlock([*exps, muIf(exp, thenPart)]);

MuExp muIf(me:muExists(str label, MuExp body), MuExp thenPart)
    = muBlock(auxVars + pre + muIf(flatArgs[0], thenPart))
      when <true, auxVars, pre, flatArgs> := flattenArgs([me]);

// ---- muIfExp ---------------------------------------------------------------

default MuExp muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart)
    = muIfElse(cond, thenPart, elsePart)
    when noSequentialExit(thenPart) || noSequentialExit(elsePart) || muBlock(_) := thenPart || muBlock(_) := elsePart;

MuExp muIfExp(MuExp cond, MuExp thenPart, muFailReturn(AType t))
    = muIfElse(cond, thenPart, muFailReturn(t));
    
MuExp muIfExp(muValueBlock(AType t, [*MuExp exps, MuExp exp]), MuExp thenPart, MuExp elsePart)
    = muValueBlock(t, [*exps, muIfExp(exp, thenPart, elsePart)]);

MuExp muIfExp(muBlock([*MuExp exps, MuExp exp]), MuExp thenPart, MuExp elsePart)
    = muValueBlock(avalue(), [*exps, muIfExp(exp, thenPart, elsePart)]);


MuExp muIfExp(me:muExists(str label, MuExp body), MuExp thenPart, MuExp elsePart) 
    = muValueBlock(avalue(), auxVars + pre + muIfExp(flatArgs[0], thenPart, elsePart))
      when <true, auxVars, pre, flatArgs> := flattenArgs([me]);

MuExp muIfExp(muCon(c), MuExp thenPart, MuExp elsePart) = c ? thenPart : elsePart;

MuExp muIfExp(muIfExp(MuExp cond, MuExp thenPart1, MuExp elsePart1), MuExp thenPart2, MuExp elsePart2)
    = muIfExp(cond, muIfExp(thenPart1, thenPart2, elsePart2), muIfExp(elsePart1, thenPart2, elsePart2));

// ---- muIfElse --------------------------------------------------------------

MuExp muIfElse(muCon(true), MuExp thenPart, MuExp elsePart) = thenPart
    when /muFail(_) !:= thenPart;
MuExp muIfElse(muSucceed(str label), MuExp thenPart, MuExp elsePart) = thenPart;

MuExp muIfElse(muIfElse(MuExp cond, MuExp thenPart1, MuExp elsePart1), MuExp thenPart2, MuExp elsePart2)
    = muIfElse(cond, muIfElse(thenPart1, thenPart2, elsePart2), muIfElse(elsePart1, thenPart2, elsePart2));

MuExp muIfElse(muIfExp(MuExp cond, MuExp thenPart1, MuExp elsePart1), MuExp thenPart2, MuExp elsePart2)
    = muIfElse(cond, muIfElse(thenPart1, thenPart2, elsePart2), muIfElse(elsePart1, thenPart2, elsePart2));
    
MuExp muIfExp(muIfElse(MuExp cond, MuExp thenPart1, MuExp elsePart1), MuExp thenPart2, MuExp elsePart2)
    = muIfElse(cond, muIfExp(thenPart1, thenPart2, elsePart2), muIfExp(elsePart1, thenPart2, elsePart2));
    
MuExp muIfElse(muIf(MuExp cond, MuExp thenPart1), MuExp thenPart2, MuExp elsePart2)
    = muIfElse(cond, muBlock([thenPart1, thenPart2]), elsePart2);

MuExp muIfElse(muFail(str label), MuExp thenPart, MuExp elsePart) = elsePart;

MuExp muIfElse(MuExp cond, MuExp thenPart, muBlock([])) = muIf(cond, thenPart);

MuExp muIfElse(MuExp cond, muIfExp(MuExp cond1, MuExp thenPart1, MuExp elsePart1), MuExp elsePart) 
    = muIfElse(cond, muIfElse(cond1, thenPart1, elsePart1), elsePart);
    
MuExp muIfElse(MuExp cond, MuExp thenPart, muIfExp(MuExp cond1, MuExp thenPart1, MuExp elsePart1)) 
    = muIfElse(cond, thenPart, muIfElse(cond1, thenPart1, elsePart1));
    
MuExp muIfElse(muValueBlock(AType t, [*MuExp exps, MuExp exp]), MuExp thenPart, MuExp elsePart)
    = muBlock([*exps, muIfElse(exp, thenPart, elsePart)]); 

MuExp muIfElse(muBlock([*MuExp exps, MuExp exp]), MuExp thenPart, MuExp elsePart)
    = muBlock([*exps, muIfElse(exp, thenPart, elsePart)]); 

MuExp muIfElse(me:muExists(str _, MuExp _), MuExp thenPart, MuExp elsePart)
    = muBlock(auxVars + pre + muIfElse(flatArgs[0], thenPart, elsePart))
      when <true, auxVars, pre, flatArgs> := flattenArgs([me]);

// ---- muExists ---------------------------------------------------------------

MuExp muExists(str btscope, muIfExp(MuExp cond, MuExp thenPart, MuExp elsePart))
    =  muExists(btscope, muIfElse(cond, thenPart, elsePart));
    
    
// ---- muForAll --------------------------------------------------------------

MuExp muForAll(str label, MuExp var, AType iterType, muValueBlock(AType _, [*MuExp exps, MuExp iterable]), MuExp body, MuExp falseCont)
    =  muValueBlock(iterType, [*exps, muForAll(label, var, iterType, iterable, body, falseCont)]);
       
// ---- muRegExpCompile -------------------------------------------------------
 
MuExp muRegExpCompile(muValueBlock(AType t, [*MuExp exps, MuExp regExp]), MuExp subject)
    = muValueBlock(t, [ *exps, muRegExpCompile(regExp, subject)]);

// ============ Flattening Rules ================================================
// TODO: shoud go to separate module (does not work in interpreter)

bool shouldFlattenIfExp(MuExp arg)
    =    muIfExp(_, MuExp thenPart, MuExp elsePart) := arg 
      && (shouldFlatten(thenPart) || shouldFlatten(elsePart));

bool shouldFlatten(MuExp arg) {
    if( muValueBlock(_t, _elems) := arg 
       || muAssign(MuExp _var, MuExp _exp) := arg
       || muVarInit(MuExp _var, MuExp _exp) := arg
       || muConInit(MuExp _var, MuExp _exp) := arg
       || muInsert( AType _tp, MuExp _exp) := arg
       || muSetField(AType _resultType, AType _baseType, MuExp _baseExp, value _fieldIdentity, MuExp _repl) := arg
       || muExists(str _btscope, MuExp _exp) := arg 
       || muIfElse(_cond, _thenPart, _elsePart) := arg 
       || muWhileDo(str _ab, MuExp _cond, MuExp _body) := arg
       || muBlock(_) := arg 
       || shouldFlattenIfExp(arg)
       ){
        return true;
   } 
   return false;
}
 
int nauxVars = -1;
         
// Rascal primitives
tuple[bool flattened, list[MuExp] auxVars, list[MuExp] pre, list[MuExp] post] flattenArgs(list[MuExp] args){
    if(!isEmpty(args) && any(arg <- args , shouldFlatten(arg))){
        pre = [];
        newArgs = [];
        auxVars = [];
        for(MuExp arg <- args){
            switch(arg){
            case muValueBlock(_, elems): {
                pre += elems[0..-1];
                lst = elems[-1];
                <flLst, auxLst, preLst, postLst> = flattenArgs([lst]);
                auxVars += auxLst;
                pre += preLst;
                newArgs += postLst;
            } 
            case muBlock(elems): {
                if(!isEmpty(elems)){
                    pre += elems[0..-1];
                    lst = elems[-1];
                    <flLst, auxLst, preLst, postLst> = flattenArgs([lst]);
                    auxVars += auxLst;
                    pre += preLst;
                    newArgs += postLst;
                 }
            } 
            case muAssign(MuExp var, MuExp exp): {
                 <fl1, aux1, pre1, post1> = flattenArgs([exp]);
                 if(fl1){
                    auxVars += aux1;
                    pre += pre1;
                    newArgs += muAssign(var, size(post1) == 1? post1[0] : muValueBlock(avalue(), post1));
                 } else {
                    newArgs += arg;
                 }
            }
            case muVarInit(MuExp var, MuExp exp): {
                 <fl1, aux1, pre1, post1> = flattenArgs([exp]);
                 if(fl1){
                    auxVars += aux1;
                    pre += pre1;
                    newArgs += muVarInit(var, size(post1) == 1 ? post1[0] : muValueBlock(avalue(), post1));
                 } else {
                    newArgs += arg;
                 }
            }
            case muConInit(MuExp var, MuExp exp): {
                 <fl1, aux1, pre1, post1> = flattenArgs([exp]);
                 if(fl1){auxVars += aux1;
                    pre += pre1;
                    newArgs += muConInit(var, size(post1) == 1 ? post1[0] : muValueBlock(avalue(), post1));
                 } else {
                    newArgs += arg;
                 }
            } 
            case muInsert(AType tp, MuExp exp): {
                <fl1, aux1, pre1, post1> = flattenArgs([exp]);
                if(fl1){
                    auxVars += aux1;
                    pre += pre1;
                    newArgs += muInsert(tp, size(post1) == 1 ? post1[0] : muValueBlock(avalue(), post1));
                } else {
                    newArgs += arg;
                }
            }
            case muSetField(AType resultType, AType baseType, MuExp baseExp, value fieldIdentity, MuExp repl): {
                 <fl1, aux1, pre1, post1> = flattenArgs([repl]);
                 if(fl1){
                    auxVars += aux1;
                    pre += pre1;
                    newArgs += muSetField(resultType, baseType, baseExp, fieldIdentity, size(post1) == 1? post1[0] : muValueBlock(avalue(), post1));
                } else {
                    newArgs += arg;
                }
            }
            case me: muExists(_, _): {
                nauxVars += 1;
                aux = muTmpIValue("$aux<nauxVars>", |global-state:///|, abool());
                auxVars += muVarInit(aux, muCon(false));
                pre += muAssign(aux, me);
                newArgs += aux;
            }
            case muIfElse(cond, thenPart, elsePart): {   // Should always be converted into muIfExp
                <_, auxIf, preIf, newIf> = flattenConditional(cond, thenPart, elsePart);
                auxVars += auxIf;
                pre += preIf;
                newArgs += newIf;
            }
            case me: muWhileDo(str _, MuExp _, MuExp _): {
                nauxVars += 1;
                aux = muTmpIValue("$aux<nauxVars>", |global-state:///|, alist(avalue()));
                auxVars += muVarInit(aux, muCon([]));
                pre += muAssign(aux, me);
                newArgs += aux;
               
            }
            case muIfExp(cond, thenPart, elsePart): {
                <flIf, auxIf, preIf, newIf> = flattenConditional(cond, thenPart, elsePart);
                if(flIf){
                    auxVars += auxIf;
                    pre += preIf;
                    newArgs += newIf;
                } else {
                    newArgs += arg;
                }
            }
            default:
                newArgs += arg;
            }
        }
        return <!isEmpty(auxVars) || !isEmpty(pre), auxVars, pre, newArgs>;
    } else {
       return <false, [], [], args>;
    }
}

// Flatten a conditional expression that occurs as argument.
// Only the pre-computations of the condition can be hoisted
tuple[bool flattened, list[MuExp] auxVars, list[MuExp] pre, MuExp post] flattenConditional(MuExp cond, MuExp thenPart, MuExp elsePart){
    <flCond, auxCond, preCond, postCond> = flattenArgs([cond]);
    <flThen, auxThen, preThen, postThen> = flattenArgs([thenPart]);
    <flElse, auxElse, preElse, postElse> = flattenArgs([elsePart]);
    newCond = size(postCond) == 1 ? postCond[0] : muValueBlock(avalue(), postCond);
    newThen = size(postThen) == 1 ? postThen[0] : muValueBlock(avalue(), postThen);
    newElse = size(postElse) == 1 ? postElse[0] : muValueBlock(avalue(), postElse);
    auxVars = auxCond + auxThen + auxElse;
    if(isEmpty(preThen) && isEmpty(preElse)){
        return <flCond || flThen || flElse, auxVars, preCond, muIfExp(newCond, newThen, newElse)>;
    }
    nauxVars += 1;
    aux = muTmpIValue("$aux<nauxVars>", |global-state:///|, alub(getType(newThen), getType(newElse)));
    auxVars += muVarDecl(aux);
    ifStat = muIfElse(newCond, muBlock(preThen + muAssign(aux, newThen)), muBlock(preElse + muAssign(aux, newElse)));
    return <true, auxVars, preCond + ifStat, aux>;
}

MuExp muOCall(MuExp fun, AType atype, list[MuExp] args, lrel[str kwpName, MuExp exp] kwargs, loc src){
    <b1, auxVars1, pre1, flatArgs1> = flattenArgs(args);
    <b2, auxVars2, pre2, flatArgs2> = flattenArgs(kwargs<1>);
   
    if((b1 || b2) && !(isEmpty(pre1) && isEmpty(pre2))){
        kwargs2 = [<kwargs[i].kwpName, flatArgs2[i]> | int i <- index(kwargs)];
        return muValueBlock(getResult(atype), auxVars1 + auxVars2 + pre1 + pre2 + muOCall(fun, atype, flatArgs1, kwargs2, src));
    } else {
        fail;
    }
}
     
MuExp muPrim(str op, AType result, list[AType] details, list[MuExp] args, loc src)
    = muValueBlock(result, auxVars + pre + muPrim(op, result, details, flatArgs, src))
when <true, auxVars, pre, flatArgs> := flattenArgs(args);

MuExp muKwpActuals(lrel[str kwpName, MuExp exp] kwpActuals)
    = muValueBlock(avalue(), auxVars + pre + muKwpActuals([<kwpActuals[i].kwpName, flatArgs[i]> | int i <- index(kwpActuals)])) // TODO: make type more precise
    when <true, auxVars, pre, flatArgs> := flattenArgs(kwpActuals<1>);
      
MuExp muKwpMap(lrel[str kwName, AType atype, MuExp defaultExp] defaults)
    = muValueBlock(avalue(), auxVars + pre + muKwpMap([<dflt.kwName, dflt.atype, flatArgs[i]> | int i <- index(defaults), dflt := defaults[i]])) // TODO: make type more precise
    when <true, auxVars, pre, flatArgs> := flattenArgs(defaults<2>);  
    
MuExp muAssign(MuExp var, MuExp exp)
    = muValueBlock(getType(exp), auxVars + pre + muAssign(var, flatArgs[0]))
    when <true, auxVars, pre, flatArgs> := flattenArgs([exp]);

MuExp muVarInit(MuExp var, MuExp exp)
    = muValueBlock(getType(exp), auxVars + pre + muVarInit(var, flatArgs[0]))
    when <true, auxVars, pre, flatArgs> := flattenArgs([exp]);   
    
MuExp muConInit(MuExp var, MuExp exp)
    = muValueBlock(getType(exp), auxVars + pre + muConInit(var, flatArgs[0]))
    when <true, auxVars, pre, flatArgs> := flattenArgs([exp]);
       
MuExp muInsert(AType t, MuExp arg)
    = muValueBlock(t, auxVars + pre + muInsert(t, flatArgs[0]))
    when <true, auxVars, pre, flatArgs> := flattenArgs([arg]);
    
// muVisit
MuExp muVisit(str visitName, MuExp subject, list[MuCase] cases, MuExp defaultExp, VisitDescriptor vdescriptor)
   = muValueBlock(avalue(), auxVars + pre + muVisit(visitName, flatArgs[0], cases, defaultExp, vdescriptor))
    when <true, auxVars, pre, flatArgs> := flattenArgs([subject]);

//muSwitch
MuExp muSwitch(str label, MuExp exp, list[MuCase] cases, MuExp defaultExp, bool useConcreteFingerprint)        // switch over cases for specific value
    = muValueBlock(avalue(), auxVars + pre + muSwitch(label, flatArgs[0], cases, defaultExp, useConcreteFingerprint)) //TODO: make type more precise
    when <true, auxVars, pre, flatArgs> := flattenArgs([exp]);

//muThrow

MuExp muThrow(muValueBlock(AType t, list[MuExp] exps), loc src)
    = muValueBlock(t, exps[0..-1] + muThrow(exps[-1], src));

MuExp muTreeAppl(MuExp p, list[MuExp] args, loc src){
    if(muCon(Production pcon) := p && all(arg <- args, muCon(_) := arg)){
        argscon = [ argcon | arg <- args, muCon(argcon) := arg ];
        return muCon(appl(pcon, argscon)[src=src]);
    }
    fail;
}

MuExp muTreeAppl(MuExp prod, muValueBlock(AType _, [*MuExp pre, MuExp last]), loc src)
   = muValueBlock(treeType, [*pre, muTreeAppl(prod, last, src)]);
   
MuExp muTreeAppl(MuExp prod, args:[*_, muValueBlock(AType _, [*MuExp _, MuExp _]), *_], loc src) {
   preWork = [];
   results = for(a <- args) {
      if (muValueBlock(AType _, [*MuExp block, MuExp last]) := a) {
        preWork += block;
        append last;
      }
      else {
        append a;
      }
   }
   
   return muValueBlock(treeType, [*preWork, muTreeAppl(prod, results, src)]);
}

// muTreeChar

MuExp muTreeChar(muCon(int c)) = muCon(char(c));

// mu(Get/Set)(Kw)Field
   
MuExp muGetField(AType resultType, AType baseType, muValueBlock(AType _, [*MuExp pre, MuExp last]), str fieldName)
    = muValueBlock(resultType, [*pre, muGetField(resultType, baseType, last, fieldName)]);

MuExp muGetKwField(AType resultType, AType baseType, muValueBlock(AType _, [*MuExp pre, MuExp last]), str fieldName, str moduleName)
   = muValueBlock(resultType, [*pre, muGetKwField(resultType, baseType, last, fieldName, moduleName)]);

MuExp muSetField(AType resultType, AType baseType, muValueBlock(AType _, [*MuExp pre, MuExp last]), value fieldIdentity, MuExp repl)
   = muValueBlock(resultType, [*pre, muSetField(resultType, baseType, last, fieldIdentity, repl)]);
   
MuExp muSetField(AType resultType, AType baseType,  MuExp base, value fieldIdentity, MuExp repl)
    = muValueBlock(resultType, auxVars + pre + muSetField(resultType, baseType, base, fieldIdentity, flatArgs[0]))
   when <true, auxVars, pre, flatArgs> := flattenArgs([repl]);
   
MuExp muValueIsSubtypeOf(MuExp exp, AType tp) = muCon(true) when !isVarOrTmp(exp) && exp has atype && exp.atype == tp;
MuExp muValueIsComparable(MuExp exp, AType tp) = muCon(true) when !isVarOrTmp(exp) && exp has atype && exp.atype == tp;

MuExp muTemplateAdd(MuExp template, AType atype, MuExp exp)
   = muValueBlock(astr(), auxVars + pre + muTemplateAdd(template, atype, flatArgs[0]))
   when <true, auxVars, pre, flatArgs> := flattenArgs([exp]);

/*
 *  Constant folding rules for muPrim
 *  See: lang::rascalcore::compile::Rascal2muRascal::RascalConstantCall for constant folding of selected calls
 */
 
bool allConstant(list[MuExp] args) { b = isEmpty(args) || all(a <- args, muCon(_) := a); return b; }

// Integer addition

MuExp muPrim("add", aint(), [aint(), aint()], [muCon(int n1), muCon(int n2)], loc src) = muCon(n1 + n2);

MuExp muPrim("add", aint(), [aint(), aint()], [muPrim("add", aint(), [aint(), aint()], [MuExp e, muCon(int n1)], loc src1), muCon(int n2)], loc src2) =
      muPrim("add", aint(), [aint(), aint()], [e, muCon(n1 + n2)], src2);

MuExp muPrim("add", aint(), [aint(), aint()], [muCon(int n1), muPrim("add", aint(), [aint(), aint()], [muCon(int n2), MuExp e], loc src1)], loc src2)  =
      muPrim("add", aint(), [aint(), aint()], [muCon(n1 + n2), e], src2);

// Integer subtraction
 
MuExp muPrim("subtract", aint(), [aint(), aint()], [muCon(int n1), muCon(int n2)], loc src) = muCon(n1 - n2);

MuExp muPrim("subtract", aint(), [aint(), aint()], [muPrim("subtract", aint(), [aint(), aint()], [MuExp e, muCon(int n1)], loc src1), muCon(int n2)], loc src2) =
      muPrim("subtract", aint(), [aint(), aint()], [e, muCon(n1 - n2)], src2);

MuExp muPrim("subtract", aint(), [aint(), aint()], [muCon(int n1), muPrim("subtract", aint(), [aint(), aint()], [muCon(int n2), MuExp e], loc src1)], loc src2)  =
      muPrim("subtract", aint(), [aint(), aint()], [muCon(n1 - n2), e], src2);      

// Unary minus 
MuExp muPrim("negative", aint(), [aint()], [muCon(int n)], loc src2)  = muCon(-n);
MuExp muPrim("negative", areal(), [areal()], [muCon(real r)], loc src2)  = muCon(-r);
MuExp muPrim("negative", arat(), [arat()], [muCon(rat r)], loc src2)  = muCon(-r);

// Integer multiplication
MuExp muPrim("product", aint(), [aint(), aint()], [muCon(int n1), muCon(int n2)], loc src) = muCon(n1 * n2);

MuExp muPrim("product", aint(), [aint(), aint()], [muPrim("product", aint(), [aint(), aint()], [MuExp e, muCon(int n1)], loc src1), muCon(int n2)], loc src2) =
      muPrim("product", aint(), [aint(), aint()], [e, muCon(n1 * n2)], src2);

MuExp muPrim("product", aint(), [aint(), aint()], [muCon(int n1), muPrim("product", aint(), [aint(), aint()], [muCon(int n2), MuExp e], loc src1)], loc src2)  =
      muPrim("product", aint(), [aint(), aint()], [muCon(n1 * n2), e], src2);

// String concatenation
MuExp muPrim("add", astr(), [astr(), astr()], [muCon(str s1), muCon(str s2)], loc src) = muCon(s1 + s2);

MuExp muPrim("add", astr(), [astr(), astr()], [muPrim("add", astr(), [astr(), astr()], [MuExp e, muCon(str s1)], loc src1), muCon(str s2)], loc src2) =
      muPrim("add", astr(), [astr(), astr()], [e, muCon(s1 + s2)], src2);

MuExp muPrim("add", astr(), [astr(), astr()], [muCon(str s1), muPrim("add", astr(), [astr(), astr()], [muCon(str s2), MuExp e], loc src1)], loc src2)  =
      muPrim("add", astr(), [astr(), astr()], [muCon(s1 + s2), e], src2);

// Create composite datatypes
MuExp muPrim("create_list", AType r, [AType elm], list[MuExp] args, loc src) = muCon([a | muCon(a) <- args]) 
      when allConstant(args);

MuExp muPrim("create_set", AType r, [AType e], list[MuExp] args, loc src) = muCon({a | muCon(a) <- args}) 
      when allConstant(args);
    
MuExp muPrim("create_map", AType r, [AType k, AType v], list[MuExp] args, loc src) {
      if(allConstant(args)){
            try {
                  return muCon((args[i].c : args[i+1].c | int i <- [0, 2 .. size(args)]));
            } catch _:;
      }
      fail;
}
           
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1)], loc src) = muCon(<v1>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2)], loc src) = muCon(<v1, v2>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3)], loc src) = muCon(<v1, v2, v3>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4)], loc src) = muCon(<v1, v2, v3, v4>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5)], loc src) = muCon(<v1, v2, v3, v4, v5>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5), muCon(v6)], loc src) = muCon(<v1, v2, v3, v4, v5, v6>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5), muCon(v6), muCon(v7) ], loc src) = muCon(<v1, v2, v3, v4, v5, v6, v7>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5), muCon(v6), muCon(v7), muCon(v8) ], loc src) = muCon(<v1, v2, v3, v4, v5, v6, v7, v8>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5), muCon(v6), muCon(v7), muCon(v8), muCon(v9) ], loc src) = muCon(<v1, v2, v3, v4, v5, v6, v7, v8, v9>);
MuExp muPrim("create_tuple", atuple(atypeList([*AType _])), [*AType _], [muCon(v1), muCon(v2), muCon(v3), muCon(v4), muCon(v5), muCon(v6), muCon(v7), muCon(v8), muCon(v9),  muCon(v10) ], loc src) = muCon(<v1, v2, v3, v4, v5, v6, v7, v8, v9, v10>);

MuExp muPrim("create_node", AType r, [*AType _], [muCon(str name), *MuExp args, muKwpActuals(lrel[str kwpName, MuExp exp] kwpActuals)], loc src) 
    = isEmpty(kwpActuals) ? muCon(makeNode(name, [a | muCon(a) <- args])) 
                          : muCon(makeNode(name, [a | muCon(a) <- args], keywordParameters = (kwpName: exp | <kwpName, muCon(exp)> <- kwpActuals)))  
      when allConstant(args), allConstant(kwpActuals<1>);