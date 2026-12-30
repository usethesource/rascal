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
module lang::rascalcore::compile::Rascal2muRascal::RascalStatement

import IO;
import ValueIO;
import Node;
import Map;
import Set;
import String;
import ParseTree;
import util::Math;
import util::Reflective;

import lang::rascalcore::check::AType;
//import lang::rascalcore::check::ATypeUtils;
import lang::rascalcore::check::Fingerprint;
import lang::rascalcore::check::NameUtils;
import lang::rascalcore::check::BacktrackFree;

import lang::rascalcore::compile::Rascal2muRascal::TmpAndLabel;
import lang::rascalcore::compile::Rascal2muRascal::ModuleInfo;
import lang::rascalcore::compile::Rascal2muRascal::RascalDeclaration;
import lang::rascalcore::compile::Rascal2muRascal::RascalExpression;
import lang::rascalcore::compile::Rascal2muRascal::RascalPattern;
import lang::rascalcore::compile::Rascal2muRascal::RascalType;
import lang::rascalcore::compile::Rascal2muRascal::TypeUtils;

import lang::rascalcore::compile::muRascal::AST;
import lang::rascalcore::compile::util::Names;

/*
 * Translate Rascal statements to muRascal using the functions:
 * - MuExp translateStats(Statement* statements, ...)
 * - MuExp translate(Statement s, ...).
 */

/********************************************************************/
/*                  Translate statements                            */
/********************************************************************/

MuExp translateStats(Statement* statements) = muBlock([ translate(stat) | stat <- statements ]);

// Normalize expression to statement

MuExp toStat(muIfExp(c, t, f)) = muIfElse(c, toStat(t), toStat(f));
default MuExp toStat(MuExp exp) = exp;

/********************************************************************/
/*                  Translate one statement                         */
/********************************************************************/

// -- assert statement -----------------------------------------------
	
MuExp translate(s: (Statement) `assert <Expression expression> ;`) {
    if(assertsEnabled()){
       return muIfExp(translate(expression), 
                       muCon(true),
    				   muPrim("assert_fails", abool(), [astr()], [muCon("")], s.src));
    }
    return muCon(true);
}    

MuExp translate(s: (Statement) `assert <Expression expression> : <Expression message>;`) {
    if(assertsEnabled()){
       return muIfExp(translate(expression), 
                       muCon(true),
    			       muPrim("assert_fails", abool(), [astr()], [translate(message)], s.src));
    }
    return muCon(true);
}

// -- single expression statement ------------------------------------

MuExp translate((Statement) `<Expression expression> ;`) {
    return translate(expression);
}

// -- visit statement ------------------------------------------------

MuExp translate(s: (Statement) `<Label label> <Visit visitItself>`) {
    visitCode = translateVisit(label, visitItself);
    if(muVisit(_, _, _, _, _) := visitCode && alwaysLeavesFunction(visitCode)){
        // The Java compiler does not know that the visit never completes: end with a (never executed) throw.
        return muBlock([visitCode, muThrow(muCon("Visit should have returned"), s.src)]);
    }
    return visitCode;
}

// -- while statement -------------------------------------------------

MuExp translate(s: (Statement) `<Label label> while ( <{Expression ","}+ conditions> ) <Statement body>`) {
    whileName = getLabel(label, "WHILE");
    whileBT = "<whileName>_BT";
    loc fuid = topFunctionScope();
    enterLoop(whileName,fuid);
    
    loopBody = muBlock([]);
    conds = normalizeAnd([c | Expression c <- conditions]);
    btscopes = addBTScopesSeq(conds, whileBT, ());
    if(all(Expression c <- conditions, backtrackFree(c)) && isFailFree(body)){
        enterFailScope(label, whileName, whileName);
        loopBody = translateLoopBody(body);
        falseCont = muBreak(whileName);
        for(int i <- reverse(index(conds))){
            cond = conds[i];
            loopBody = i == 0 ? whileDo(whileName, translate(cond), loopBody)
                              : muIfExp(translate(cond), loopBody, falseCont);
        }
        loopBody = muExists(whileBT, loopBody);
    } else {
        my_resume = getResume(conds, btscopes, noResume=whileBT);
        enterFailScope(label, whileName, my_resume);
        // `fail` in body gives the next solution of the conditions (see enterFailScope),
        // `continue` and normal completion of body evaluate the conditions again.
        wbody = muBlock([ translateLoopBody(body), muContinue(whileName) ]);
        loopBody = muExists(whileBT, 
                       muWhileDo(whileName, muCon(true), 
                                 translateAndConds(btscopes, 
                                                   conds, 
                                                   wbody,
                                                   muBreak(whileName),
                                                   normalize=toStat)
                                )
                       );
    }
    
    code = muBlock([]);
    if(containsAppend(body)){     
        writer = muTmpListWriter("listwriter_<whileName>", fuid);                                                           
        code = muValueBlock(getType(s),
                       [ muConInit(writer, muPrim("open_list_writer", avalue(), [], [], s.src)),
                         loopBody,
                         muPrim("close_list_writer", avalue(), [avalue()], [writer], s.src)
                       ]);
    } else {
        //code = loopBody;
        code = muValueBlock(getType(s), [ loopBody, muCon([]) ]);
    }
   
    leaveLoop();
    leaveFailScope();
    return code;
}

// Does the translated condition need statements (e.g., for any, all, or a match)? Then it cannot be used as condition of a Java loop.
bool needsStatements(MuExp cond) = muValueBlock(_, _) := cond || muBlock(_) := cond || muExists(_, _) := cond;

// Leave the loop with the given label when cond does not hold, otherwise continue with exp
MuExp breakUnless(str label, MuExp cond, MuExp exp){
    cond_val = muTmpIValue(nextTmp("cond_val"), topFunctionScope(), abool());
    return muBlock([ muVarInit(cond_val, cond), muIfElse(cond_val, exp, muBreak(label)) ]);
}

MuExp whileDo(str label, MuExp cond, MuExp body)
    = needsStatements(cond) ? muWhileDo(label, muCon(true), breakUnless(label, cond, body))
                            : muWhileDo(label, cond, body);

// When cond needs statements, it is evaluated at the start of each iteration except the first one, 
// since a `continue` in body has to evaluate cond as well.
MuExp doWhile(str label, MuExp body, MuExp cond){
    if(!needsStatements(cond)) return muDoWhile(label, body, cond);
    first = muTmpIValue(nextTmp("first"), topFunctionScope(), abool());
    return muBlock([ muVarInit(first, muCon(true)),
                     muWhileDo(label, muCon(true), 
                               muBlock([ muIfElse(first, muAssign(first, muCon(false)), breakUnless(label, cond, muBlock([]))),
                                         body
                                       ]))
                   ]);
}

MuExp translateLoopBody(Statement body){
    return translate(body);
}

// Due to the similarity of some statements and their template version, we present both versions together
MuExp translateTemplate(MuExp template, str indent, (StringTemplate) `while ( <Expression condition> ) { <Statement* preStats> <StringMiddle body> <Statement* postStats> }`){
    whileName = nextLabel();
    whileBT = "<whileName>_BT";
    loc fuid = topFunctionScope();
    enterLoop(whileName,fuid);
    
    conds = [ condition ];
    btscopes = addBTScopesSeq(normalizeAnd(conds), whileBT, ());
    
    code = muExists(whileBT, muWhileDo(whileName, 
                     muCon(true), 
                     //muBlock([ 
                               translateAndConds(btscopes,
                                                 conds,
                                                 muBlock([ translateStats(preStats), translateMiddle(template, indent, body), translateStats(postStats), muContinue(whileName) ]), 
                                                 muBreak(whileName),
                                                 normalize=toStat)
                            //   ,
                             //  muBlock([]) // muBreak(whileName)
                            // ])
                             ));
    //iprintln(code);
    leaveLoop();
    return code;
}

// -- do while statement ---------------------------------------------

MuExp translate(s: (Statement) `<Label label> do <Statement body> while ( <Expression condition> ) ;`) {
    doName = getLabel(label, "DO");
    loc fuid = topFunctionScope();
    enterLoop(doName,fuid);
    
    conds = [condition];
           
    loopBody = doWhile(doName, 
                       translateLoopBody(body), 
                       translate(condition));     
    code = muBlock([]);
    if(containsAppend(body)){
        writer = muTmpListWriter("listwriter_<doName>", fuid);        
        code = muValueBlock(getType(s),
                            [ muConInit(writer,muPrim("open_list_writer", avalue(), [], [], s.src)), 
                              loopBody,
                              muPrim("close_list_writer", avalue(), [avalue()], [writer], s.src)
                            ]);
    } else {
        code = muValueBlock(getType(s), [ loopBody, muCon([]) ]);
    }
                          
    leaveLoop();
    return code;
}

MuExp translateTemplate(MuExp template, str indent, (StringTemplate) `do { < Statement* preStats> <StringMiddle body> <Statement* postStats> } while ( <Expression condition> )`) {
    doName = nextLabel();
    loc fuid = topFunctionScope();  
    enterLoop(doName,fuid);
   
    conds = [ condition ];
    btscopes = addBTScopesSeq(normalizeAnd(conds), doName, ());
    code = muWhileDo(doName, 
                     muCon(true),
                     muBlock([ translateStats(preStats),
                               translateMiddle(template, indent, body),
                               translateStats(postStats),
                               translateAndConds(btscopes, conds, muContinue(doName), muBreak(doName), normalize=toStat )
                             ]));
          
    leaveLoop();
    return code;
}

// -- for statement --------------------------------------------------

MuExp translate(s: (Statement) `<Label label> for ( <{Expression ","}+ generators> ) <Statement body>`) {
    forName = getLabel(label, "FOR");
    loc fuid = topFunctionScope();
    
    conds = normalizeAnd([c | Expression c <- generators]);
    btscopes = addBTScopesSeq(conds, forName, ());
    resume = getResume(conds, btscopes, noResume=forName);
    enterLoop(forName, fuid, next=resume); // both `continue` and `fail` in body give the next solution of the generators
    enterFailScope(label, forName, resume);
    loopBody = translateLoopBody(body);
    leaveFailScope();
    loopBody = muExists(forName, translateForEach(btscopes, conds, loopBody, muFail(forName)));
    code = muBlock([]);
    if(containsAppend(body)){ 
        writer = muTmpListWriter("listwriter_<forName>", fuid);                         
        code = muValueBlock(getType(s),
                            [ muConInit(writer, muPrim("open_list_writer", avalue(), [], [], s.src)),
                              loopBody,
                              muPrim("close_list_writer", avalue(), [avalue()], [writer], s.src)
                            ]);
    } else {
        code = muValueBlock(avoid(), [ loopBody, muCon([]) ]);
    }
    
    leaveLoop();
    return code;
}

// An (unprecise) check on the occurrence of nested append statements
// A more precise check would look for appends belonging to the current loop statement
bool containsAppend(Statement body) = /(Statement) `append <DataTarget _> <Statement _>` := body;

MuExp translateTemplate(MuExp template, str indent, (StringTemplate) `for ( <{Expression ","}+ generators> ) { <Statement* preStats> <StringMiddle body> <Statement* postStats> }`){
    forName = nextLabel();
    loc fuid = topFunctionScope();
    enterLoop(forName,fuid);
    
    conds = normalizeAnd([c | Expression c <- generators]);
    btscopes = addBTScopesSeq(conds, forName, ());
    
    code = muExists(forName, 
                   translateForEach(btscopes, 
                                  conds,
                                  muBlock([ translateStats(preStats),  
                                            translateMiddle(template, indent, body),
                                            translateStats(postStats)
                                          ]),
                                  muFail(forName)
                                 ));
    leaveLoop();
    return code;
} 

// -- if then statement ----------------------------------------------

MuExp translate(s:(Statement) `<Label label> if ( <{Expression ","}+ conditions> ) <Statement thenStatement>`) {
    ifName = getLabel(label, "IF");
    conds = normalizeAnd([c | Expression c <- conditions]);
    btscopes = addBTScopesSeq(conds, ifName, ());
   
    code = muBlock([]);
    if(all(Expression c <- conditions, backtrackFree(c)) && isFailFree(thenStatement)){
        enterFailScope(label, ifName, ifName);
        code = translateAndConds(btscopes, 
                                 conds, 
                                 translate(thenStatement),
                                 muBlock([]),
                                 normalize=toStat);
    } else {
        resume = getResume(conds, btscopes, noResume=ifName);
        enterFailScope(label, ifName, resume);
        thenCode = translate(thenStatement);
        if(hasSequentialExit(thenCode) && !exitViaReturn(thenCode)){
            // Normal completion of the then part leaves the if statement.
            thenCode = muBlock([thenCode, muSucceed(ifName)]);
        }
        code = muExists(ifName,
                       translateAndConds(btscopes, 
                                         conds, 
                                         thenCode,
                                         muBlock([]),
                                         normalize=toStat));
    }
    leaveFailScope();
    return code;
}

MuExp translateTemplate(MuExp template, str indent, (StringTemplate) `if (<{Expression ","}+ conditions> ) { <Statement* preStats> <StringMiddle body> <Statement* postStats> }`){
    ifName = nextLabel();
    
    conds = normalizeAnd([c | Expression c <- conditions]);
    btscopes = addBTScopesSeq(conds, ifName, ());
    
    thenCode = muBlock([ translateStats(preStats),
                         translateMiddle(template, indent, body),
                         translateStats(postStats)
                       ]);
    if(all(Expression c <- conds, backtrackFree(c))){
        return translateAndConds(btscopes, conds, thenCode, muBlock([]));
    }
    if(hasSequentialExit(thenCode)){
        // Normal completion of the then part leaves the if template, otherwise other matches would be tried.
        thenCode = muBlock([thenCode, muSucceed(ifName)]);
    }
    return muExists(ifName, translateAndConds(btscopes, conds, thenCode, muBlock([]), normalize=toStat));
}    

// -- if then else statement -----------------------------------------

bool isFailFree(Statement s) = /(Statement) `fail <Target _>;` !:= s;

MuExp translate(s:(Statement) `<Label label> if ( <{Expression ","}+ conditions> ) <Statement thenStatement> else <Statement elseStatement>`) {
    elseCode = translate(elseStatement);

    ifName = getLabel(label, "IF");
    conds = normalizeAnd([c | Expression c <- conditions]);
    btscopes = addBTScopesSeq(conds, ifName, ());
  
    code = muBlock([]);
    
    if(failsAtOnePlace(conds) && isFailFree(thenStatement)){
        enterFailScope(label, ifName, ifName);
        code = translateAndConds(btscopes, 
                                 conds, 
                                 muBlock([translate(thenStatement)]), 
                                 elseCode, 
                                 normalize=toStat);
    } else {
        resume = getResume(conds, btscopes, noResume=ifName);
        enterFailScope(label, ifName, resume);
        thenCode = translate(thenStatement);
        // The else part is generated once, also when the conditions can fail at several places:
        // exhausting the conditions leaves the muExists for ifName and continues with the else part;
        // normal completion of the then part has to skip the else part: leave the enclosing ifElseName.
        ifElseName = nextLabel("<ifName>_ELSE");
        if(hasSequentialExit(thenCode) && !exitViaReturn(thenCode)){
            thenCode = muBlock([thenCode, muSucceed(ifElseName)]);
        }
        code = muExists(ifElseName,
                        muBlock([muExists(ifName,
                                    translateAndConds(btscopes,
                                                      conds,
                                                      thenCode,
                                                      muBlock([]),
                                                      normalize=toStat)),
                                 elseCode]));
    }
    leaveFailScope();
    return code;
}

MuExp translateTemplate(MuExp template, str indent, (StringTemplate) `if ( <{Expression ","}+ conditions> ) { <Statement* preStatsThen> <StringMiddle thenString> <Statement* postStatsThen> }  else { <Statement* preStatsElse> <StringMiddle elseString> <Statement* postStatsElse> }`){              
    ifName = nextLabel();
    
    conds = normalizeAnd([c | Expression c <- conditions]);
    btscopes = addBTScopesSeq(conds, ifName, ());
    
    thenCode = muBlock([ translateStats(preStatsThen), 
                         translateMiddle(template, indent, thenString),
                         translateStats(postStatsThen)
                       ]);
    elseCode = muBlock([ translateStats(preStatsElse), 
                         translateMiddle(template, indent, elseString),
                         translateStats(postStatsElse)
                       ]);
    if(failsAtOnePlace(conds)){
        return muValueBlock(astr(), [ translateAndConds(btscopes, conds, thenCode, elseCode) ]);
    }
    // As for the if-then-else statement: exhausting the conditions leaves the muExists for ifName and continues with
    // the else part; normal completion of the then part skips the else part by leaving the enclosing ifElseName.
    ifElseName = nextLabel("<ifName>_ELSE");
    if(hasSequentialExit(thenCode)){
        thenCode = muBlock([thenCode, muSucceed(ifElseName)]);
    }
    return muExists(ifElseName,
                    muBlock([ muExists(ifName, translateAndConds(btscopes, conds, thenCode, muBlock([]), normalize=toStat)),
                              elseCode
                            ]));
} 

// -- switch statement -----------------------------------------------

MuExp translate(s: (Statement) `<Label label> switch ( <Expression expression> ) { <Case+ cases> }`) = translateSwitch(s);

/*
 * Optimized switch translation that uses a SWITCH instruction.
 * A table is constructed that maps a "fingerprint" of the switch value to a label associated with a MuExp to handle that case.
 * Special attention is needed for case patterns that spoil this simple scheme, i.e. they lead to pattern overlap, typically
 * a top level (typed variable) or a regular expression. The overlap between constructors and nodes is also considered carefully:
 * All spoiler cases are prepended to the default case. A case that follows a spoiler that can match the same values
 * is handled in the same way, since the cases have to be tried in the order in which they are given.
 */
MuExp translateSwitch((Statement) `<Label label> switch ( <Expression expression> ) { <Case+ cases> }`) {
    loc fuid = topFunctionScope();
    switchName = getLabel(label, "SWITCH");
    switchVal = muTmpIValue(nextTmp("switchVal"), fuid, getType(expression));
    the_cases = [ c | Case c <- cases ];

    useConcreteFingerprint = hasConcretePatternsOnly(the_cases);
    <case_code, default_code> = translateSwitchCases(switchName, switchVal, fuid, useConcreteFingerprint, the_cases, muSucceedSwitchCase(switchName));
    
    return muBlock([ muConInit(switchVal, translate(expression)),
                     muSwitch(switchName, switchVal, case_code, default_code, useConcreteFingerprint)
                   ]);
}

/*
 *	In the context of switches, a type is "spoiled" when overlap between case patterns will
 *  prevent a direct selection of the relevant case based on the switch value alone.
 *  Typical examples:
 *  - a regexp pattern will spoil type str
 *  - a pattern `int n` will spoil type int
 *  - a pattern 'node nd` will spoil all ADT cases
 *  - a pattern `str s(3)` will spoil type node
 *
 */

bool isSpoiler(Pattern pattern, int fp){
    if(fp == getFingerprintDefault())
    	return true;
	if(pattern is variableBecomes || pattern is typedVariableBecomes)
		return isSpoiler(pattern.pattern, fp);
	if(pattern is splice || pattern is splicePlus || pattern is asType) 
		return isSpoiler(pattern.argument, fp);
		
	return
 	      pattern is qualifiedName
 	   || pattern is multiVariable
 	   || pattern is negative
 	   || pattern is literal && pattern.literal is regExp
 	   || pattern is typedVariable
 	   || pattern is callOrTree && !(pattern.expression is qualifiedName)
 	   || pattern is descendant 
 	   || pattern is anti
 	   || getOuterType(pattern) == "node"
 	   ;
}

// Can a value have both types? (This may be true for types without common values, but not the other way around)

bool mayOverlap(AType t1, AType t2)
    =  /aparameter(_, _) := [t1, t2]
    || comparable(t1, t2)
    || isListAType(t1) && isListAType(t2)    // e.g., [] is both a list[int] and a list[str]
    || isSetAType(t1) && isSetAType(t2)
    || isMapAType(t1) && isMapAType(t2)
    || isTupleAType(t1) && isTupleAType(t2)
    || t1 has adtName && t2 has adtName && t1.adtName == t2.adtName;

// The indices of the cases that cannot be selected by the fingerprint of the switch value: the spoilers and
// the cases that follow one of these cases and can match the same values.

list[int] getSequentialCases(list[Case] cases, bool useConcreteFingerprint){
    list[int] sequential = [];
    list[AType] types = [];
    for(int i <- index(cases), cases[i] is patternWithAction){
        pattern = cases[i].patternWithAction.pattern;
        patType = getType(pattern);
        if(isSpoiler(pattern, fingerprint(pattern, patType, useConcreteFingerprint)) || any(tp <- types, mayOverlap(tp, patType))){
            sequential += i;
            types += patType;
        }
    }
    return sequential;
}

// btscopes should contain the backtracking scopes for pwa.pattern, with caseLabel as enter label

map[int, list[MuExp]] addPatternWithActionCode(str switchName, MuExp switchVal, loc fuid, PatternWithAction pwa, map[int, list[MuExp]] table, int key, str caseLabel, MuExp succeedCase, BTSCOPES btscopes){
    stringVisitUpdate = inStringVisit() && pwa.pattern is literal && pwa.pattern.literal is string ? [ muStringSetMatchedInVisit(size("<pwa.pattern.literal>") - 2)] : [];
 
    patType =  getType(pwa.pattern);
    check_subtype = muValueIsSubtypeOf(switchVal, patType);
	if(pwa is arbitrary){    
        if(backtrackFree(pwa.pattern)){
            enterFailScope(caseLabel, caseLabel);
            statCode = translate(pwa.statement);
            if(!noSequentialExit(statCode)){
                statCode = muBlock([statCode, succeedCase]);
            }
            table[key] += [ muIf(check_subtype,
                                 muExists(caseLabel, translatePat(pwa.pattern, patType, switchVal, btscopes,
                                          muBlock([*stringVisitUpdate, statCode]),
                                          muBlock([]))))
                          ]; 
            leaveFailScope();                   
        } else {   
            enterFailScope(caseLabel, getResume([pwa.pattern], btscopes, noResume=caseLabel));
            statCode = translate(pwa.statement);
            leaveFailScope();
            if(!noSequentialExit(statCode)){
                statCode = muBlock([statCode, succeedCase]);
            }  
                                      
            table[key] += [ muIf(check_subtype, 
                                 muExists(caseLabel, translatePat(pwa.pattern, patType, switchVal, btscopes,
                                          statCode,
                                          muBlock([]))))
                          ];   
       }

	 } else  {
	    replacement = muTmpIValue(nextTmp("replacement"), fuid, getType(pwa.replacement.replacementExpression));
	    enterFailScope(caseLabel, caseLabel);
	    replacementCode = translate(pwa.replacement.replacementExpression);
        list[Expression] conditions = (pwa.replacement is conditional) ? [ e | Expression e <- pwa.replacement.conditions ] : [];
        btscopes = addBTScopesSeq(normalizeAnd(conditions), caseLabel, btscopes);
        replcond = muValueIsSubtypeOfValue(replacement, switchVal); 
        table[key] += [ muIf(check_subtype,
                             muExists(caseLabel, translatePat(pwa.pattern, patType, switchVal, btscopes,
                                      translateAndConds(btscopes,
                                                        conditions, 
                                                        muBlock([ *stringVisitUpdate,
                                                                  muVarInit(replacement, replacementCode), 
                                                                  muIfElse( replcond, muInsert(replacement.atype, replacement), muFailCase(switchName))
                                                               ]),
                                                        muBlock([]), //muFailCase(switchName),
                                                        normalize=toStat), 
                                                        muBlock([]))))
                           ]; 
         leaveFailScope();                                 
	 }
	     
	 return table;
}

tuple[list[MuCase], MuExp] translateSwitchCases(str switchName, MuExp switchVal, loc fuid, bool useConcreteFingerprint, list[Case] cases, MuExp succeedCase) {
  map[int,list[MuExp]] table = ();      // label + generated code per case
  MuExp default_code = muBlock([]); //muSucceedSwitchCase(switchName); // default code for default case
  for(c <- cases){
    if(c is \default){
        if(muSucceedVisitCase(_) := succeedCase){
            // A fail in the default of a visit only leaves the default: the visit continues with the next node
            defaultLabel = "<switchName>_DEFAULT";
            enterFailScope(defaultLabel, defaultLabel);
            default_code = translate(c.statement);
            leaveFailScope();
            if(/muFail(defaultLabel) := default_code){
                default_code = muExists(defaultLabel, default_code);
            }
        } else {
            default_code = translate(c.statement);
        }
    }
  }
  default_table = (getFingerprintDefault() : []);
  sequentialCases = getSequentialCases(cases, useConcreteFingerprint);
  for(int i <- sequentialCases){
      c = cases[i];
      caseLabel = "<switchName>_CASE_<getFingerprintDefault()>_<i>"; // unique, also in nested switches and visits
      btscopes = getBTScopes(c.patternWithAction.pattern, caseLabel);
      default_table = addPatternWithActionCode(switchName, switchVal, fuid, c.patternWithAction, default_table, getFingerprintDefault(), caseLabel, succeedCase, btscopes);
  }
  default_code = muBlock(default_table[getFingerprintDefault()] + default_code);
 
  for(int i <- index(cases)){ //c <- reverse(cases)){
      c = cases[i];
     
	  if(c is patternWithAction, i notin sequentialCases){
	    pwa = c.patternWithAction;
	    key = fingerprint(pwa.pattern, getType(pwa.pattern), useConcreteFingerprint);
	    if(!table[key]?) table[key] = [];
	    caseLabel = "<switchName>_CASE_<abs(key)>_<i>";
	    btscopes = getBTScopes(pwa.pattern, caseLabel);
	    table = addPatternWithActionCode(switchName, switchVal, fuid, pwa, table, key, caseLabel, succeedCase, btscopes);
	  }
   }
   
   //for(key <- table){
   // table[key] += muSucceedSwitchCase(switchName);
   //}
 
   return < [ muCase(key, muBlock(table[key]))
            | key <- table
            ], default_code 
         >;
}

// -- fail statement -------------------------------------------------

MuExp translate(s: (Statement) `fail <Target target> ;`) {
    failTarget = target is empty ? getFailTarget() : getFailTarget(prettyPrintName(target.name));
    return isEmpty(failTarget) ? muFailReturn(getType(currentFunctionDeclaration())) : muFail(failTarget);
}

// -- break statement ------------------------------------------------

MuExp translate((Statement) `break <Target target> ;`) = 
    target is empty ? muBreak(currentLoop()) : muBreak("<target.name>");
    //TODO: rewritten due to compiler issue (conditional exp moved before call): muBreak(target is empty ? currentLoop() : "<target.name>");
 
// -- continue statement ---------------------------------------------

MuExp translate((Statement) `continue <Target target> ;`) = 
    target is empty ? muContinue(getContinueTarget()) : muContinue(getContinueTarget("<target.name>"));
    //TODO: rewritten due to compiler issue (conditional exp moved before call): muContinue(target is empty ? ... : ...);

// -- filter statement -----------------------------------------------

MuExp translate((Statement) `filter ;`) =
    muFilterReturn();

// -- solve statement ------------------------------------------------

MuExp translate(s: (Statement) `solve ( <{QualifiedName ","}+ variables> <Bound bound> ) <Statement body>`) = 
    translateSolve(s);

MuExp translateSolve((Statement) `solve ( <{QualifiedName ","}+ variables> <Bound bound> ) <Statement body>`) {
   loc fuid = topFunctionScope();
   iterations = muTmpInt(nextTmp("iterations"), fuid);          // count number of iterations
   change = muTmpBool(nextTmp("change"), fuid);		            // keep track of any changed value
 
   vars = [ var | QualifiedName var <- variables];
   varCode = [ translate(var) | QualifiedName var <- variables ];
   varTmps = [ nextTmp("<var>") | QualifiedName var <- variables ];
   
   return muBlock([ muVarInit(iterations, (bound is empty) ? muCon(1000000) : muToNativeInt(translate(bound.expression))),
    				muRequireNonNegativeBound(iterations),
                    muVarInit(change, muCon(true)),
                    muWhileDo(nextLabel("while"),
                        muAndNativeBool(change, muGreaterEqNativeInt(iterations, muCon(0))), 
                        muBlock([ muAssign(change, muCon(false)),
                                  *[ muVarInit(muTmpIValue(varTmps[i], fuid, getType(vars[i])), varCode[i]) | int i <- index(varCode) ],
                                  translateLoopBody(body),
                                 *[ muIf(muPrim("notequal", abool(), [getType(vars[i]), getType(vars[i])], [muTmpIValue(varTmps[i],fuid, getType(vars[i])), varCode[i]], bound.src), muAssign(change, muCon(true))) 
             			          | int i <- index(varCode)    //TODO: prefer index(variables) here
             			          ],
                                  muIncNativeInt(iterations, muCon(-1)) 
                                ]))
                       ]);
}

// -- try statement --------------------------------------------------

MuExp translate((Statement) `try <Statement body> <Catch+ handlers>`)
    = translateTry(body, [handler | handler <- handlers], [Statement]";");

MuExp translate((Statement) `try <Statement body> <Catch+ handlers> finally <Statement finallyBody>`)
    = translateTry(body, [handler | handler <- handlers], finallyBody);

MuExp translateTry(Statement body, list[Catch] handlers, Statement finallyBody){
    if(body is emptyStatement){
        return muBlock([]);
    }
    list[Catch] defaultCases = [ handler | Catch handler <- handlers, handler is \default ];
    list[Catch] otherCases   = [ handler | Catch handler <- handlers, !(handler is \default) ];
    patterns = [ handler.pattern | Catch handler <- otherCases ];
    
    // If there is no default catch, compute lub of pattern types,
    // this gives optimization of the handler search based on types
    lubOfPatterns = !isEmpty(defaultCases) ? avalue() : avoid();
    if(isEmpty(defaultCases)) {
        lubOfPatterns = ( lubOfPatterns | alub(it, getType(p.src)) | Pattern p <- patterns );
    }
    // Introduce temporary variables that are bound within a catch block to a thrown exception and to its contained value
    loc fuid = topFunctionScope();
    tmp = nextTmp("thrown");
    thrown = muTmpIValue(tmp, fuid, avalue()/*lubOfPatterns*/);   // TODO: resolve this
    thrown_as_exception = muTmpException("<tmp>_as_exception", fuid);
 
    // When no handler applies, re-throw the exception from the catch block
    rethrow = muThrow(thrown_as_exception, |unknown:///|);

    bigCatch = muCatch(thrown_as_exception, thrown, translateCatches(rethrow, thrown, handlers));
    return muTry(translate(body), bigCatch, translate(finallyBody));
}

MuExp translateCatches(MuExp rethrow, MuExp thrown, list[Catch] catches) {
  // Translate a list of catch blocks into one catch block.
  // catch_code is the code for the handlers that follow the current one; a handler that always applies drops it.
 
  catch_code = rethrow;
  for(Catch c <- reverse(catches)){
      MuExp exp = muBlock([]);
      if(c is binding) {
          patType = getType(c.pattern);
          ifname = nextLabel();
          btscopes = getBTScopes(c.pattern, ifname);
          // A fail in the body gives the next match of the pattern, or the next handler when there is none
          failTarget = getResume([c.pattern], btscopes, noResume=ifname);
          enterFailScope(ifname, failTarget);
          trBody = c.body is emptyStatement ? muBlock([]) : translate(c.body);
          leaveFailScope();
          bodyMayFail = /muFail(failTarget) := trBody;
          isBoundVariable = c.pattern is qualifiedName && !isWildCard("<c.pattern.qualifiedName>") && !isDefinition(c.pattern.src);
          
          if(bodyMayFail || isBoundVariable || !(c.pattern is literal || c.pattern is typedVariable || c.pattern is qualifiedName || mayCopyFalseCont(c.pattern))){
              if(noSequentialExit(trBody)){
                  catch_code = muBlock([ muIf(muValueIsSubtypeOf(thrown, patType),
                                              muExists(ifname, translatePat(c.pattern, patType, thrown, btscopes, trBody, muBlock([])))),
                                         catch_code
                                       ]);
              } else {
                  // Record whether the handler has been completed
                  handled = muTmpBool(nextTmp("catch_handled"), topFunctionScope());
                  catch_code = muBlock([ muVarInit(handled, muCon(false)),
                                         muIf(muValueIsSubtypeOf(thrown, patType),
                                              muExists(ifname, translatePat(c.pattern, patType, thrown, btscopes,
                                                                            muBlock([trBody, muAssign(handled, muCon(true)), muSucceed(ifname)]),
                                                                            muBlock([])))),
                                         muIfElse(handled, muBlock([]), catch_code)
                                       ]);
              }
              continue;
          }
          if(c.pattern is literal) {
              exp = muIfElse(muEqual(thrown, translate(c.pattern.literal)), trBody, catch_code);
          } else if(c.pattern is typedVariable) {
              varType = translateType(c.pattern.\type);
              if(isWildCard("<c.pattern.name>")){ 
                   exp = asubtype(getType(thrown), patType)
                         ? trBody
                         : muIfElse(muValueIsSubtypeOf(thrown, varType), trBody, catch_code);
              } else {
                  <fuid, pos> = getVariableScope("<c.pattern.name>", c.pattern.name.src);
                  patVar = muVar("<c.pattern.name>", fuid, pos, varType, patternVariableId());
                  var_init_body = muBlock([ muVarInit(patVar, thrown), trBody ]);
                  exp = asubtype(getType(thrown), patType)
                       ? var_init_body
                       : muIfElse(muValueIsSubtypeOf(thrown, varType), var_init_body, catch_code);
              }
                            
          } else if(c.pattern is qualifiedName){
              varType = getType(c.pattern);
              if(isWildCard("<c.pattern.qualifiedName>")){
                  exp = trBody;
              } else {
                  <fuid,pos> = getVariableScope("<c.pattern.qualifiedName>", c.pattern.qualifiedName.src);
                  patVar = muVar("<c.pattern.qualifiedName>", fuid, pos, varType, patternVariableId());
                  exp = muBlock([muVarInit(patVar, thrown), trBody]);
              }
          } else {
              exp = translatePat(c.pattern, patType, thrown, btscopes, trBody, catch_code);
          }
          catch_code = asubtype(getType(thrown), patType) ? exp : muIfElse(muValueIsSubtypeOf(thrown, patType), exp, catch_code);
      } else {
        catch_code = c.body is emptyStatement ? muBlock([]) : translate(c.body);
      }
   }
   return catch_code;
}

// -- labeled statement ----------------------------------------------

MuExp translate((Statement) `<Label label> { <Statement+ statements> }`) =
    muBlock([translate(stat) | Statement stat <- statements]);

// -- assignment statement -------------------------------------------    

MuExp translate(s: (Statement) `<Assignable assignable> <Assignment operator> <Statement statement>`) { 
    return translateAssignment(s);
} 

MuExp translateAssignment((Statement) `<Assignable assignable> <Assignment operator> <Statement statement>`) =
    assignTo(assignable, "<operator>", getType(statement), translate(statement));

// apply assignment operator 
    
MuExp applyOperator(str operator, Assignable assignable, AType rhs_type, MuExp rhs) {
    
    if(operator == "="){
        return rhs;
    }
   
    if(operator == "?="){
        oldval = getValues(assignable);
        assert size(oldval) == 1 : "applyOperator";   
        return translateIfDefinedOtherwise(oldval[0], rhs, assignable.src);
    }
    
    oldval = getValues(assignable);
     
    op1 = ("+=" : "add", "\<\<=" : "add", "\>\>=" : "add", "-=" : "subtract", "*=" : "product", "/=" : "divide", "&=" : "intersect")[operator];
    
    assert size(oldval) == 1 : "applyOperator";
    return muPrim(op1, getType(assignable), [getType(assignable), rhs_type],  [*oldval, rhs], assignable.src); 
}

str getAssignOp(str operator){
    return  ("=" : "replace", "+=" : "add", "-=" : "subtract", "*=" : "product", "/=" : "divide", "&=" : "intersect")[operator]; 
}
    
// assignTo: assign the rhs of the assignment (possibly modified by an assign operator) to the assignable
    
MuExp assignTo(a: (Assignable) `<QualifiedName qualifiedName>`, str operator, AType rhs_type, MuExp rhs) {
    return mkAssign("<qualifiedName>", qualifiedName.src, applyOperator(operator, a, rhs_type, rhs));
}

MuExp assignTo(a: (Assignable) `<Assignable receiver> [ <Expression subscript> ]`, str operator, AType rhs_type, MuExp rhs) =
     assignTo(receiver, "=", rhs_type, muPrim("update", getType(receiver), [getType(receiver)], [*getValues(receiver), translate(subscript), applyOperator(operator, a, rhs_type, rhs)], a.src));
    
MuExp assignTo(a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst> .. <OptionalExpression optLast> ]`, str operator, AType rhs_type, MuExp rhs) =
    assignTo(receiver, "=", rhs_type, muPrim("<getOuterType(receiver)>_slice_<getAssignOp(operator)>", getType(receiver), [getType(receiver)], [*getValues(receiver), translateOpt(optFirst), muNoValue(), translateOpt(optLast), rhs], a.src) );

MuExp assignTo(a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst> , <Expression second> .. <OptionalExpression optLast> ]`, str operator, AType rhs_type, MuExp rhs) =
     assignTo(receiver, "=", rhs_type, muPrim("<getOuterType(receiver)>_slice_<getAssignOp(operator)>", getType(receiver), [getType(receiver)], [*getValues(receiver), translateOpt(optFirst), translate(second), translateOpt(optLast), rhs], a.src));

MuExp assignTo(a: (Assignable) `<Assignable receiver> . <Name field>`, str operator, AType rhs_type, MuExp rhs) {
    assignableType = getType(a);
    receiverType = getType(receiver);
    //println("getValues(receiver)[0]: <getValues(receiver)[0]>");
    res = 
     isTupleAType(receiverType) 
     ? assignTo(receiver,  "=", receiverType, muPrim("update", receiverType, [receiverType], [*getValues(receiver), muCon(getTupleFieldIndex(receiverType, "<field>")), applyOperator(operator, a, rhs_type, rhs)], a.src) )
     : assignTo(receiver, "=",  receiverType, muSetField(receiverType, receiverType, getValues(receiver)[0], "<field>", applyOperator(operator, a, rhs_type, rhs)) );
     return res;
}

MuExp assignTo(Assignable a: (Assignable) `<Assignable receiver> ? <Expression defaultExpression>`, str operator, AType rhs_type, MuExp rhs) = 
    assignTo(receiver, "=", rhs_type, applyOperator(operator, a, rhs_type, rhs));
    

MuExp assignTo(a: (Assignable) `\<  <{Assignable ","}+ elements> \>`, str operator, AType rhs_type, MuExp rhs) {
    loc fuid = topFunctionScope();
    elems = [ e | Assignable e <- elements];   // hack since elements[i] yields a value result;
    nelems = size(elems); // size_assignables
    
    tmp = muTmpIValue(nextTmp(), fuid, rhs_type);
 
    return muBlock( muVarInit(tmp, applyOperator(operator, a, rhs_type, rhs)) + 
                    [ assignTo(elems[i], "=", rhs_type, muPrim("subscript", avalue()/*getType(elems[i])*/, [getType(a), aint()], [tmp, muCon(i)], a.src) )
                    | i <- [0 .. nelems]
                    ]);
}

MuExp assignTo(Assignable a: (Assignable) `<Name name> ( <{Assignable ","}+ arguments> )`, str operator, AType rhs_type, MuExp rhs) { 
    loc fuid = topFunctionScope();
    elems = [ e | Assignable e <- arguments];  // hack since elements[i] yields a value result;
    nelems = size(elems);
    tmp = muTmpIValue(nextTmp(), fuid, rhs_type);
   
    return muBlock( muVarInit(tmp, applyOperator(operator, a, rhs_type, rhs)) + 
                    [ assignTo(elems[i], "=", rhs_type, muPrim("subscript", avalue(), [getType(a), aint()], [tmp, muCon(i)], a.src) )
                    | i <- [0 .. nelems]
                    ]);
}

MuExp assignTo(Assignable a: (Assignable) `<Assignable receiver>@<Name annotation>`, str operator, AType rhs_type, MuExp rhs) =

    getOuterType(receiver) == "atuple" 
     ? assignTo(receiver, "=", rhs_type, muPrim("update", rhs_type, [getType(receiver)], [*getValues(receiver), muCon(getTupleFieldIndex(getType(receiver.src), "<annotation>")), applyOperator(operator, a, rhs_type, rhs)], a.src) )
     : assignTo(receiver, "=", rhs_type, muSetField(getType(a), getType(receiver), getValues(receiver)[0], "<annotation>", applyOperator(operator, a, rhs_type, rhs)) );

    //assignTo(receiver, "=", rhs_type, muSetAnno(getValues(receiver)[0], getType(a), "<annotation>", applyOperator(operator, a, rhs_type, rhs)));
    
// getValues: get the current value(s) of an assignable

list[MuExp] getValues((Assignable) `<QualifiedName qualifiedName>`) = 
    [ mkVar("<qualifiedName>", qualifiedName.src) ];
    
list[MuExp] getValues(Assignable a: (Assignable) `<Assignable receiver> [ <Expression subscript> ]`) {
    return [ muPrim("subscript", getType(a) /*avalue()*/, [getType(receiver), getType(subscript)], [*getValues(receiver), translate(subscript)], a.src) ];
}
    
list[MuExp] getValues(Assignable a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst> .. <OptionalExpression optLast> ]`) {
    ot = getType(a);
    return [ muPrim("slice", ot, [ot], [ *getValues(receiver), translateOpt(optFirst), muNoValue(), translateOpt(optLast) ], a.src) ];
}
   
list[MuExp] getValues(Assignable a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst>, <Expression second> .. <OptionalExpression optLast> ]`) {
    ot = getType(a);
    return [ muPrim("slice", ot, [ot], [ *getValues(receiver), translateOpt(optFirst),translate(second), translateOpt(optLast) ], a.src) ];
}

list[MuExp] getValues(Assignable a:(Assignable) `<Assignable receiver> . <Name field>`) { 
    receiverType = getType(receiver);
    //println(receiverType);
    //println(getType(field));
    resultType = getType(a);
    ufield = unescape("<field>");
    if(isTupleAType(receiverType) || isLocAType(receiverType)){
        return [ muGetField(resultType, receiverType, getValues(receiver)[0], ufield) ];
    }
    <definingModule, consType, isKwp> =  getConstructorInfo(receiverType, getType(field), ufield);
    
    return isKwp ? [ muGetKwField(resultType, consType, getValues(receiver)[0], ufield, definingModule) ]
                 : [ muGetField(resultType, consType, getValues(receiver)[0], ufield) ];
}    

list[MuExp] getValues(Assignable a: (Assignable) `<Assignable receiver> ? <Expression defaultExpression>`) = 
     [ translateIfDefinedOtherwise(getValues(receiver)[0], translate(defaultExpression), a.src) ];

list[MuExp] getValues((Assignable) `\<  <{Assignable ","}+ elements > \>` ) = [ *getValues(elm) | Assignable elm <- elements ];

list[MuExp] getValues((Assignable) `<Name name> ( <{Assignable ","}+ arguments> )` ) = [ *getValues(arg) | Assignable arg <- arguments ];

list[MuExp] getValues(Assignable a: (Assignable) `<Assignable receiver>@<Name annotation>`) 
//{
//    receiverType = getType(receiver);
//    ufield = unescape("<annotation>");
//    <consType, isKwp> =  getConstructorInfo(getType(receiver), getType(annotation), ufield);
//    return isKwp ? [ muGetKwField(consType, receiverType, getValues(receiver)[0], ufield) ]
//                 : [ muGetField(consType, receiverType, getValues(receiver)[0], ufield) ];
//}
    = [ muGetAnno(getValues(receiver)[0], getType(a), unescape("<annotation>")) ];

default list[MuExp] getValues(Assignable a) {
    throw "getValues: unhandled case <a>";
}

// getReceiver: get the final receiver of an assignable

Assignable getReceiver(Assignable a: (Assignable) `<QualifiedName qualifiedName>`) = a;
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver> [ <Expression subscript> ]`) = getReceiver(receiver);
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst> .. <OptionalExpression optLast> ]`) = getReceiver(receiver);
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver> [ <OptionalExpression optFirst>, <Expression second> .. <OptionalExpression optLast> ]`) = getReceiver(receiver);  
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver> . <Name field>`) = getReceiver(receiver); 
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver> ? <Expression defaultExpression>`) = getReceiver(receiver); 
Assignable getReceiver(Assignable a: (Assignable) `<Name name> ( <{Assignable ","}+ arguments> )`) = a;
Assignable getReceiver(Assignable a: (Assignable) `\< <{Assignable ","}+ elements> \>`) =  a;
Assignable getReceiver(Assignable a: (Assignable) `<Assignable receiver>@<Name annotation>`) = getReceiver(receiver); 

// -- empty statement ------------------------------------------------

MuExp translate((Statement) `;`) = 
    muBlock([]);

//MuExp translate(s: (Statement) `global <Type \type> <{QualifiedName ","}+ names> ;`) { throw("globalDirective"); }

// -- return statement -----------------------------------------------

MuExp translate(s:(Statement) `return <Statement statement>`) {
    if((Statement) `<Expression exp>;` := statement)
        return translateReturnStat(getType(s), exp);
    else
        return translateReturn(getType(s), statement);
}

MuExp  translateReturn(AType resultType, (Statement) `;`)
    = muReturn0();

//MuExp translateReturn(s:(Statement) `return <Statement statement>`)
//    = translateReturn(getType(s), statement);
   
MuExp translateReturnStat(AType resultType, Expression expression) {
	// If the 'return' is used in the scope of a try-catch-finally block,
	// the respective 'finally' block must be executed before the function returns
	if((Expression) `{ <Statement+ statements> }` := expression){
	   return translateReturn(resultType, statements);
	}
	//resultType = getType(expression);
	//if(hasFinally()) { // TODO adapt
	//    loc fuid = topFunctionScope();
	//	str varname = asTmp(nextLabel());
	//	result = muTmpIValue(nextLabel("result"), fuid, resultType);
	//	return muValueBlock(resultType, [ muConInit(result, translate(statement)), muReturn1(resultType, result) ]);
	//} 
   	if(isBoolAType(resultType)){
   	    res =  translate(expression);
   	    res = muReturn1(abool(), res);
   	    res = removeDeadCode(res);
   	    //iprintln(res);
   	    return res;                    
    } else
    if(isConditional(expression) /*&& !backtrackFree(expression)*/){
        expression = stripParens(expression);
        enter = nextTmp("RET");
        btscopes1 = getBTScopes(expression.condition, enter);
        res = muBlock([ muExists(enter, 
                                translateBool(expression.condition, btscopes1, muReturn1(resultType, translate(expression.thenExp)), muBlock([]))),
                        muReturn1(resultType, translate(expression.elseExp))
                      ]);
        //iprintln(res);
        return res;
    } else {
        res = muReturn1(resultType, translate(expression));
        //iprintln(res);
        //res = exitViaReturn(res) ? res : addReturnFalse(resultType, res); 
        //iprintln(res);
       return res;
    }
}

MuExp translateReturn(Statement+ statements){
    stats = [ stat | stat <- statements];
    return muBlock([translate(stat) | Statement stat <- stats[0..-1]] + translateReturn(stats[-1]));
}

MuExp translateReturn(AType resultType, Expression expression){
    code = translate(expression);
    if(isBoolAType(resultType)){
        switch(code){
            case muSucceed(_): return muReturn1(resultType, muCon(true));
            case muFail(_): return muReturn1(resultType, muCon(false));   
        }
    }
    return muReturn1(resultType, code);
}
    
default MuExp translateReturn(AType resultType, Statement statement){
    code = translate(statement);
    if(isBoolAType(resultType)){
        switch(code){       //TODO maybe a visit (too general?) was switch
            case muSucceed(_): return muReturn1(resultType, muCon(true));
            case muFail(_): return muReturn1(resultType, muCon(false));   
        }
    }
    return muReturn1(resultType, code);
}

// -- throw statement ------------------------------------------------

MuExp translate(s: (Statement) `throw <Statement statement>`)
    = muThrow(translate(statement),s.src);

MuExp translate(s: (Statement) `insert <DataTarget dataTarget> <Statement statement>`) // TODO: handle dataTarget
	= muInsert(getType(statement.src), translate(statement));

// -- append statement -----------------------------------------------

MuExp translate(s: (Statement) `append <DataTarget dataTarget> <Statement statement>`) {
   fuid = getCurrentLoopScope(dataTarget);
   target = "listwriter_<currentLoop(dataTarget)>" ;
   return muPrim("add_list_writer", getType(s), [avalue(), getType(statement)], [muTmpIValue(target, fuid, getType(statement)), translate(statement)], s.src);
}

// -- local function declaration statement ---------------------------------

MuExp translate(s: (Statement) `<FunctionDeclaration functionDeclaration>`) { 
    translateFunctionDeclaration(functionDeclaration); return muBlock([]); 
}

// -- local variable declaration statement ---------------------------

MuExp translate(s: (Statement) `<LocalVariableDeclaration declaration> ;`) { 
    tp = declaration.declarator.\type;
    {Variable ","}+ variables = declaration.declarator.variables;
    code = for(var <- variables){
    		  append mkAssign(unescapeName("<var.name>"), var.name.src, var is initialized ? translate(var.initial) : muNoValue());
             }
    return muBlock(code);
}

// -- unknown statement ----------------------------------------------

default MuExp translate(Statement s){
   throw "MISSING CASE FOR STATEMENT: <s>";
}

/*********************************************************************/
/*                  End of Statements                                */
/*********************************************************************/
