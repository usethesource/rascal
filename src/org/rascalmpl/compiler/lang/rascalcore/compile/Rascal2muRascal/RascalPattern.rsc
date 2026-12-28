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
module lang::rascalcore::compile::Rascal2muRascal::RascalPattern
   
import IO;
import ValueIO;
import Location;
import Node;
import Map;
import Set;
import String;
import ParseTree;
import util::Math;

import lang::rascal::\syntax::Rascal;
import lang::rascalcore::compile::muRascal::AST;

import lang::rascalcore::check::AType;
import lang::rascalcore::check::ATypeUtils;
import lang::rascalcore::check::BacktrackFree;
import lang::rascalcore::check::NameUtils;
import lang::rascalcore::compile::util::Names;

import lang::rascalcore::compile::Rascal2muRascal::Common;
import lang::rascalcore::compile::Rascal2muRascal::ModuleInfo;
import lang::rascalcore::compile::Rascal2muRascal::RascalType;
import lang::rascalcore::compile::Rascal2muRascal::TmpAndLabel;
import lang::rascalcore::compile::Rascal2muRascal::TypeUtils;

import lang::rascalcore::compile::Rascal2muRascal::RascalExpression;
/*
 * Compile the match operator and all possible patterns
 */

/*********************************************************************/
/*                  Match                                            */
/*********************************************************************/

default MuExp translateMatch(Pattern pat, Expression exp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
    expType = getType(exp);
    expTrans = translate(exp);
    if(isVarOrTmp(expTrans)){
        return translatePat(pat, expType, expTrans, btscopes, trueCont, falseCont);
    } else {
        loc fuid = topFunctionScope();
        subject_val = muTmpIValue(nextTmp("subject_val"), fuid, getType(exp));
        res = muValueBlock(abool(), [ muConInit(subject_val, expTrans), 
                                      translatePat(pat, expType, subject_val, btscopes, trueCont, falseCont) 
                                    ]);
        return res;
    }
}

/*********************************************************************/
/*                  Get Backtracking Scopes for a Pattern            */
/*********************************************************************/

// A BTSCOPE describes how a program fragment (pattern or condition) backtracks:
// - enter: the prefix for all labels that are generated for the fragment. A fragment that introduces a loop over
//          alternative matches uses it as label of that loop.
// - resume: `muFail(resume)` gives the next solution of the fragment. It is "" when there is at most one solution.
// A fragment that has no (more) solutions always executes its falseCont, outside all loops of that fragment.

alias BTSCOPE = tuple[str enter, str resume];
alias BTSCOPES = map[loc,BTSCOPE];             // Map from program fragments to backtracking scopes

// Getters on backtracking scopes

// Every pattern and expression has a scope before it is translated. Only in a concrete pattern subtrees with at most one
// solution (including all characters and layout) have no scope: use concrete=true to look them up.

BTSCOPE getBTScope(Tree t, BTSCOPES btscopes){
    l = getLoc(t);
    if(l in btscopes) return btscopes[l];
    throw "No backtracking scope for `<t>` at <l>";
}

str getEnter(Tree t, BTSCOPES btscopes) = getBTScope(t, btscopes).enter;

str getResume(Tree t, BTSCOPES btscopes, bool concrete = false) {
    if(concrete && (char(_) := t || getLoc(t) notin btscopes)) return "";
    return getBTScope(t, btscopes).resume;
}

// The label to resume at to get the next solution of a sequence of elements that are matched from left to right:
// the last element that can have more solutions. Use noResume when there is no such element.
str getResume(list[Tree] elems, BTSCOPES btscopes, str noResume = "", bool concrete = false){
    for(elem <- reverse(elems)){
        resume = getResume(elem, btscopes, concrete=concrete);
        if(!isEmpty(resume)) return resume;
    }
    return noResume;
}

// Continuation for a failure of the element at position i in a sequence of elements that are matched from left to right:
// get the next solution of the preceding elements, or falseCont when they have at most one solution.
MuExp failBefore(list[Tree] elems, int i, BTSCOPES btscopes, MuExp falseCont, str comment = "", bool concrete = false){
    resume = getResume(elems[..i], btscopes, concrete=concrete);
    return isEmpty(resume) ? falseCont : muFail(resume, comment=comment);
}

// Can t (an expression or pattern) be translated with a large falseCont?
// A concrete pattern can fail at many places, and falseCont is copied to each of them. With nested conditionals
// the generated code grows exponentially, and can exceed the maximal size of a Java method.
bool mayCopyFalseCont(Expression e) = backtrackFree(e) && !containsConcretePattern(e);
bool mayCopyFalseCont(Pattern p)    = backtrackFree(p) && !containsConcretePattern(p);

bool containsConcretePattern(Tree t) = /Pattern p := t && p is concrete;

// Is there at most one place where conds can fail, so that falseCont is not copied at all?
bool failsAtOnePlace(list[Expression] conds)
    = size(conds) == 1 && mayCopyFalseCont(conds[0]) && !(/(Expression) `<Expression _> && <Expression _>` := conds[0])
                       && !(/Pattern p := conds[0] && p is callOrTree);

// Compute backtracking scopes. The functions addBTScopes* extend btscopes with the scopes for t (and its subtrees)

BTSCOPES getBTScopes(Tree t, str enter) = addBTScopes(t, enter, ());

default BTSCOPES addBTScopes(Tree t, str enter, BTSCOPES btscopes) = setBTScope(t, enter, "", btscopes);

BTSCOPES setBTScope(Tree t, str enter, str resume, BTSCOPES btscopes){
    l = getLoc(t);
    if(l in btscopes && btscopes[l] != <enter, resume>){
        throw "Conflicting backtracking scopes for `<t>` at <l>: <btscopes[l]> and <<enter, resume>>";
    }
    btscopes[l] = <enter, resume>;
    return btscopes;
}

// t already has a scope with at most one solution, but its context gives more solutions
BTSCOPES setResume(Tree t, str resume, BTSCOPES btscopes){
    btscopes[getLoc(t)] = <getEnter(t, btscopes), resume>;
    return btscopes;
}

// t introduces a loop over alternative matches. The label of the loop is unique, since the same variable
// may occur in several patterns, e.g., `[*int x, *int y] := a, [*x, 7] := b`
BTSCOPES setLoop(Tree t, str prefix, BTSCOPES btscopes){
    enter = nextLabel("<prefix>_");
    return setBTScope(t, enter, enter, btscopes);
}

// t behaves in the same way as its subtree sub
BTSCOPES copyBTScope(Tree t, Tree sub, BTSCOPES btscopes) = setBTScope(t, getEnter(sub, btscopes), getResume(sub, btscopes), btscopes);

// A sequence of elements that are matched from left to right: each element extends the labels of its predecessor
BTSCOPES addBTScopesSeq(list[Tree] elems, str enter, BTSCOPES btscopes, BTSCOPES(Tree, str, BTSCOPES) add = addBTScopes){
    for(elem <- elems){
        btscopes = add(elem, enter, btscopes);
        enter = getEnter(elem, btscopes);
    }
    return btscopes;
}

void pretty(BTSCOPES btscopes){
    sortedEntries = sort(domain(btscopes), 
            bool(loc a, loc b) { return a.offset < b.offset ||  a.offset == b.offset && a.length > b.length;});
        
    emax = size("ENTER");
    rmax = size("RESUME");
    for(l <- sortedEntries){
        btscope = btscopes[l];
        if(size(btscope.enter) > emax) emax = size(btscope.enter);
        if(size(btscope.resume) > rmax) rmax = size(btscope.resume);
    }
    emax += 1;
    rmax += 1;
    println("<left("ENTER", emax)><left("RESUME", rmax)>");
    for(l <- sortedEntries){
        btscope = btscopes[l];
        println("<left(btscope.enter, emax)><left(btscope.resume, rmax)>: <readFile(l)>");
    }
}

/*********************************************************************/
/*                  Patterns                                         */
/*********************************************************************/

// ==== literal pattern =======================================================

default MuExp translatePat(p:(Pattern) `<Literal lit>`, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore = muBlock([])) {
    return translateLitPat(lit, subjectType, subject, btscopes, trueCont, falseCont);
}
MuExp translatePat(Literal lit, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp _restore = muBlock([]))
    = translateLitPat(lit, subjectType, subject, btscopes, trueCont, falseCont);

MuExp translateLitPat(Literal lit, AType _subjectType, MuExp subject, BTSCOPES _btscopes, MuExp trueCont, MuExp falseCont) 
  = muIfElse(muEqual(translate(lit), subject), trueCont, falseCont);

// ==== negate pattern =======================================================

MuExp translatePat(p:(Pattern) `-<Pattern pat>`, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore = muBlock([])) {
    if(pat is literal){
        if(Literal lit := pat.literal && (lit is integer || lit is \real || lit is \rational)){
            code = muPrim("negative", getType(pat), [getType(lit)], [translate(lit)], p.src);
            return muIfElse(muEqual(code, subject), trueCont, falseCont);
        }
    }

    return translatePat(pat, subjectType, subject, btscopes, falseCont, trueCont); // TODO: check this
}

// ==== regexp pattern ========================================================

BTSCOPES addBTScopes(p:(Pattern) `<RegExpLiteral _>`, str enter, BTSCOPES btscopes)
    = setLoop(p, "<enter>_REGEXP", btscopes);

MuExp translatePat(p:(Pattern) `<RegExpLiteral r>`, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore = muBlock([])) 
    = translateRegExpLiteral(r, subject, getEnter(p, btscopes), trueCont, falseCont);

/*
lexical RegExpLiteral
	= "/" RegExp* "/" RegExpModifier ;

lexical NamedRegExp
	= "\<" Name "\>" 
	| [\\] [/ \< \> \\] 
	| NamedBackslash 
	| ![/ \< \> \\] ;

lexical RegExpModifier
	= [d i m s]* ;

lexical RegExp
	= ![/ \< \> \\] 
	| "\<" Name "\>" 
	| [\\] [/ \< \> \\] 
	| "\<" Name ":" NamedRegExp* "\>" 
	| Backslash 
	// | @category="MetaVariable" [\<]  Expression expression [\>] TODO: find out why this production existed 
	;
lexical NamedBackslash
	= [\\] !>> [\< \> \\] ;
*/

map[str,str] regexpEscapes = (
"(" : "(?:",
")" : ")"
);

MuExp translateRegExpLiteral(re: (RegExpLiteral) `/<RegExp* _>/<RegExpModifier _>`, MuExp subject, str enter, MuExp trueCont, MuExp falseCont) {
   loc fuid = topFunctionScope();
   <buildRegExp,vars> = processRegExpLiteral(re);
   matcher = muTmpMatcher(nextTmp("matcher"), fuid);
   found = muTmpBool(nextTmp("found"), fuid);
   code = [ muConInit(matcher, muRegExpCompile(buildRegExp, subject)),
            muVarInit(found, muCon(true)),
            muWhileDo(enter, found,
                      muBlock([ muAssign(found, muRegExpFind(matcher)),
                                muIfElse(found,
                                    muBlock([ *[ muVarInit(vars[i], muRegExpGroup(matcher, i+1)) | i <- index(vars) ],
                                              *( inStringVisit() ? [ muRegExpSetMatchedInVisit(matcher) ]
                                                                 : [] ),
                                               trueCont
                                            ]),
                                    falseCont)
                              ]))
           
          ];
   return muValueBlock(abool(), code);
}

MuExp translateRegExpLiteral(re: (RegExpLiteral) `/<RegExp* _>/<RegExpModifier _>`, MuExp _begin, MuExp _end) {
    throw "translateRegExpLiteral: <re>";
// TODO
   //<buildRegExp,varrefs> = processRegExpLiteral(re);
   //return muApply(mkCallToLibFun("Library", "MATCH_REGEXP_IN_VISIT"), 
   //              [ buildRegExp,
   //                muCallMuPrim("make_array", varrefs),
   //                begin,
   //                end
   //              ]); 
}

tuple[MuExp exp, list[MuExp] vars] processRegExpLiteral(e: (RegExpLiteral) `/<RegExp* rexps>/<RegExpModifier modifier>`){
   loc fuid = topFunctionScope();
   fragmentCode = [];
   vars = [];
   map[str,int] varnames = ();
   str fragment = "";
   modifierString = "<modifier>";
   for(i <- [0 .. size(modifierString)]){
      fragment += "(?<modifierString[i]>)";
   }
   lrexps = [r | r <- rexps];
   len = size(lrexps); // library!
   i = 0;
   while(i < len){
      r = lrexps[i];
      //println("lregex[<i>]: <r>\nfragment = <fragment>\nfragmentCode = <fragmentCode>");
      if("<r>" == "\\"){
         suffix = "";
         if(i < len  - 1){
            suffix = "<lrexps[i + 1]>";
         }
         fragment += "\\"  + suffix;
         // TODO: compiler could not handle cond exp in: fragment += "\\" + (i < len  - 1 ? "<lrexps[i + 1]>" : "");
         i += 2;
      } else 
      if(size("<r>") == 1){
         if("<r>" == "(" && i < (len  - 1) && "<lrexps[i + 1]>" == "?"){
           fragment += "(";
         } else {
           fragment += escape("<r>", regexpEscapes);
         }
         i += 1;
      } else {
        if(size(fragment) > 0){
            fragmentCode += muCon(fragment);
            fragment = "";
        }
        switch(r){
          case (RegExp) `\<<Name name>\>`: {
                nm = "<name>";
            	if(varnames[nm]?){
            	   fragment += "\\<varnames[nm]>";
            	} else {
            	  fragmentCode += [ muPrim("str_escape_for_regexp", astr(), [getType(name)], [ translate(name) ], r.src)];
            	}
        	}
          case (RegExp) `\<<Name name>:<NamedRegExp* _>\>`: {
         		<varref, fragmentCode1> = extractNamedRegExp(r);
         		fragmentCode += fragmentCode1;
         		vars += varref;
         		varnames["<name>"] = size(vars);
         	}
          default:
        	fragmentCode += [muCon("<r>")];
        }
        i += 1;
      }
   }
   
   if(size(fragment) > 0){
      fragmentCode += muCon(fragment);
   }
   if(all(MuExp frag <- fragmentCode, muCon(_) := frag)){
      buildRegExp = muCon(intercalate("", [s | muCon(str s) <- fragmentCode]));
      return <buildRegExp, vars>;
   } else {
       swriter = muTmpStrWriter("swriter", fuid);
       buildRegExp = muValueBlock(astr(),
                                  muConInit(swriter, muPrim("open_string_writer", astr(), [], [], e.src)) + 
                                  [ muPrim("add_string_writer", astr(), [getType(exp)], [swriter, exp], e.src) | MuExp exp <- fragmentCode ] +
                                  muPrim("close_string_writer", astr(), [astr()], [swriter], e.src));
       return  <buildRegExp, vars>; 
   }  
}

tuple[MuExp var, list[MuExp] exps] extractNamedRegExp((RegExp) `\<<Name name>:<NamedRegExp* namedregexps>\>`) {
   exps = [];
   str fragment = "(";
   atStart = true;
   for(nr <- namedregexps){
       elm = "<nr>";
       if(atStart && size(trim(elm)) == 0){
       	 continue;
       }
       atStart = false;
       if(size(elm) == 1){
         fragment += escape(elm, regexpEscapes);
       } else if(elm[0] == "\\"){
         fragment += elm[0..];
       } else if((NamedRegExp) `\<<Name name2>\>` := nr){
         //println("Name case: <name2>");
         if(fragment != ""){
            exps += muCon(fragment);
            fragment = "";
         }
         exps += translate(name2);
       }
   }
   exps += muCon(fragment + ")");
   <fuid, pos> = getVariableScope("<name>", name.src);
   return <muVar("<name>", fuid, pos, astr(), patternVariableId()), exps>;
}

// ==== concrete syntax pattern ===============================================

// ---- backtracking scopes

BTSCOPES addBTScopes(t:appl(prod(label("concrete",sort("Pattern")),[label("concrete",lex("Concrete"))], {}),[Tree concrete1]), str enter, BTSCOPES btscopes){
    if(appl(prod(Symbol::label("parsed",Symbol::lex("Concrete")), [_],_),[Tree concrete2]) := concrete1){
        btscopes = addBTScopesConcrete(concrete2, enter, btscopes);
        return setBTScope(t, enter, getResume(concrete2, btscopes, concrete=true), btscopes);
    }
    return setBTScope(t, enter, "", btscopes); // Not parsed correctly, see translateConcretePattern
}

// Only the subtrees of a concrete pattern that can have more than one solution get a scope

BTSCOPES addBTScopesConcrete(t:appl(Production prod, list[Tree] args), str enter, BTSCOPES btscopes){
    if(isConcreteHole(t)) return btscopes;
    isList = Production::regular(Symbol s) := prod && isIterSymbol(s);
    for(arg <- args){
        btscopes = isList && isConcreteMultiVar(arg) ? setLoop(arg, "<enter>_HOLE", btscopes)
                                                     : addBTScopesConcrete(arg, enter, btscopes);
    }
    resume = getResume(args, btscopes, concrete=true);
    // t may have the same source location as one of its args, but then they also have the same resume label
    return isEmpty(resume) || !isEmpty(getResume(t, btscopes, concrete=true)) ? btscopes : setBTScope(t, enter, resume, btscopes);
}

default BTSCOPES addBTScopesConcrete(Tree _, str _enter, BTSCOPES btscopes) = btscopes;

// ----

// Concrete pattern was parsed correctly
MuExp translateConcretePattern(e:appl(prod(Symbol::label("parsed",Symbol::lex("Concrete")), [_],_),[Tree concrete]), 
                  AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([]))
{
    return translateParsedConcretePattern(concrete, getType(e), subjectType, subject, btscopes, trueCont, falseCont, restore=restore); 
}
  
// Concrete pattern was not parsed correctly  
MuExp translateConcretePattern(e:appl(prod(Symbol::label("typed",Symbol::lex("Concrete")), [_],_),[Tree concrete]), 
                   AType _, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) 
  = muValueBlock(avalue(),[muThrow(muCon("(compile-time) parse error in concrete syntax"), e.src)]);   

// Parsed Concrete pattern

// ---- lit, cilit

MuExp translateParsedConcretePattern(appl(prod(Symbol::lit(str s),_,_), _), AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) 
  = muIfElse(muEqual(muTreeUnparse(subjectExp), muCon(s)), trueCont, falseCont);
  
MuExp translateParsedConcretePattern(appl(prod(Symbol::cilit(str s),_,_), _), AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) 
    = muIfElse(muEqual(muTreeUnparseToLowerCase(subjectExp), muCon(toLowerCase(s))), trueCont, falseCont);

// ---- layouts

MuExp translateParsedConcretePattern(appl(prod(Symbol::layouts(_),_,_), _), AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) 
{ return trueCont; } 

// ---- Pattern variable

MuExp translateParsedConcretePattern(appl(prod(Symbol::label("$MetaHole", Symbol _),[Symbol::sort("ConcreteHole")], {\tag("holeType"(Symbol holeType))}), [ConcreteHole hole]),
                        AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
   holeName = prettyPrintName(hole.name);
   return isWildCard(holeName) ? trueCont :  muBlock([muVarInit(mkVar(holeName, hole.name.src), subjectExp), trueCont]);
}

// ---- char

MuExp translateParsedConcretePattern(t:Tree::char(int i),
                        AType patType, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) 
 = muIfElse(muEqual(muCon(char(i)), subject), trueCont, falseCont);                            

// ---- concrete lists

private MuExp translateParsedConcretePattern(t:appl(p:Production::regular(s:Symbol::iter(Symbol elem)), list[Tree] args),       
                        AType patType, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
      return translateConcreteListPat(t, symbol2atype(s), subjectType, subject, btscopes, trueCont, falseCont, restore=restore, delta=1);
}

private MuExp translateParsedConcretePattern(t:appl(p:Production::regular(s:Symbol::\iter-star(Symbol elem)), list[Tree] args),
                        AType patType, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
    return translateConcreteListPat(t, symbol2atype(s), subjectType, subject, btscopes, trueCont, falseCont, restore=restore, delta=1);
}
   
private MuExp translateParsedConcretePattern(t:appl(p:Production::regular(s:Symbol::\iter-seps(Symbol elem, list[Symbol] seps)), list[Tree] args),
                        AType patType, AType subjectType, MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) { 

    return translateConcreteListPat(t, symbol2atype(s), subjectType, subject, btscopes, trueCont, falseCont, restore=restore, delta=1+size(seps));
}

private MuExp translateParsedConcretePattern(t:appl(p:Production::regular(s:Symbol::\iter-star-seps(Symbol elem, list[Symbol] seps)), list[Tree] args),
                       AType patType, AType subjectType,  MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
    return translateConcreteListPat(t, symbol2atype(s), subjectType, subject, btscopes, trueCont, falseCont, restore=restore, delta=1+size(seps));
}

AType getTypeTree(appl(Production prod, list[Tree] args)) {
    return  symbol2atype(prod.def);
}
AType getTypeTree(t:Tree::char(int n)) = treeType;

default AType getTypeTree(Tree t){
    throw t;
}
                                             
private MuExp translateParsedConcretePattern(t:appl(prod:Production::regular(Symbol::\seq(list[Symbol] symbols)), list[Tree] args),
                       AType patType, AType subjectType,  MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
   body = trueCont;
   loc fuid = topFunctionScope();
   for (int i <- reverse(index(symbols))) {         
        subject_arg = muTmpIValue(nextTmp("subject_arg<i>"), fuid, getTypeTree(args[i]));
        body = muBlock([ muConInit(subject_arg, muSubscript(muTreeGetArgs(subject), alist(treeType), muCon(i))),
                            translateParsedConcretePattern(args[i], symbol2atype(symbols[i]), getType(subject_arg), subject_arg, btscopes, body, failBefore(args, i, btscopes, falseCont, concrete=true), restore=restore)
                       ]);
   }
   
   ///*syn*/if(label(str _, Symbol tp) := prod.def){     
   //     prod.def = tp; 
   //} 
   cond = muTreeIsProductionEqual(subject, muCon(prod));
   return muIfElse(cond, body, falseCont);         
}

// ---- opt 

private MuExp translateParsedConcretePattern(t:appl(prod:Production::regular(s:Symbol::opt(Symbol symbol)), list[Tree] args),
                       AType patType, AType subjectType,  MuExp subject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([])) {
   
    body = trueCont;
    if([Tree arg] := args, isConcreteHole(arg), Symbol::opt(_) := getConcreteHoleSymbol(arg)){
        // A hole of type opt occurs inside the opt node, but it matches the opt node itself (be it empty or not)
        body = translateParsedConcretePattern(arg, patType, subjectType, subject, btscopes, trueCont, falseCont, restore=restore);
    } else {
        if([Tree arg] := args){
            subject_arg = muTmpIValue(nextTmp("subject_opt"), topFunctionScope(), getTypeTree(arg));
            body = muBlock([ muConInit(subject_arg, muSubscript(muTreeGetArgs(subject), alist(treeType), muCon(0))),
                             translateParsedConcretePattern(arg, symbol2atype(symbol), getType(subject_arg), subject_arg, btscopes, trueCont, falseCont, restore=restore)
                           ]);
        }
        // An empty opt only matches an empty opt, and a non-empty opt only matches a non-empty one
        body = muIfElse(muEqualNativeInt(muTreeListSize(subject, subjectType), muCon(size(args))), body, falseCont);
    }
    ///*syn*/if(label(str _, Symbol tp) := prod.def){     
    //    prod.def = tp; 
    //} 
    cond = muTreeIsProductionEqual(subject, muCon(prod));
    return muIfElse(cond, body, falseCont);             
}
                       
// ---- any parse tree

default MuExp translateParsedConcretePattern(t:appl(Production prod, list[Tree] args),
                       AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore = muBlock([]))  {
   if(isConcreteHole(t)){
      holeName = getConcreteHoleName(t);
      holeSrc = getConcreteHoleVarLoc(t);
      return isWildCard(holeName) ? trueCont :  muBlock([muVarInit(mkVar(holeName, holeSrc), subjectExp), trueCont]);
   }
   body = trueCont;
   loc fuid = topFunctionScope();
   for (int i <- reverse(index(args))) {
       if(!isLayoutPat(args[i])){
           subject_arg = muTmpIValue(nextTmp("subject_arg<i>"), fuid, getTypeTree(args[i]));   
           body = muBlock([ muConInit(subject_arg, muSubscript(muTreeGetArgs(subjectExp), alist(treeType), muCon(i))),
                            translateParsedConcretePattern(args[i], symbol2atype(prod has symbols ? prod.symbols[i] : prod.def), getType(subject_arg), subject_arg, btscopes, body, failBefore(args, i, btscopes, falseCont, concrete=true), restore=restore)
                          ]);
       }
   }   
   ///*syn*/if(label(str _, Symbol tp) := prod.def){     
   //     prod.def = tp; 
   //}   
   cond = muTreeIsProductionEqual(subjectExp, muCon(prod));        
   return muIfElse(cond, body, falseCont);
}

bool isConcreteHole(t:appl(prod(Symbol::label("$MetaHole", Symbol _),[Symbol::sort("ConcreteHole")], {\tag("holeType"(Symbol holeType))}), [ConcreteHole hole])) = true;
default bool isConcreteHole(Tree t) = false;

Symbol getConcreteHoleSymbol(appl(Production::prod(Symbol::label("$MetaHole", Symbol _),[Symbol::sort("ConcreteHole")], {\tag("holeType"(Symbol holeType))}), [ConcreteHole _]))
    = (Symbol::\iter-seps(s, []) := holeType) ? Symbol::\iter(s)
                                              : ((Symbol::\iter-star-seps(s, []) := holeType) ? Symbol::\iter-star(s) : holeType);
    
loc getConcreteHoleVarLoc(h: appl(Production _prod, list[Tree] args)) {
	//println("getConcreteHoleVarLoc: <h>");
	if(args[0].args[4].args[0].src?){
	    //iprintln(args[0].args[4].args[0]);
		return args[0].args[4].args[0].src;
	}
	if(args[0].args[4].src?){
		println("getConcreteHoleVarLoc: moved up one level to get loc: <h>");
		return args[0].args[4].src;
	}
	println("getConcreteHoleVarLoc: Missing loc:");
	iprintln(h);
	println("hole: <args[0].args[4].args[0]>");
	iprintln(args[0].args[4].args[0]);
	//println("<h@\loc?>, <(args[0])@\loc?>,  <(args[0].args[4])@\loc?>, <(args[0].args[4].args[0])@\loc?>");
	throw "getConcreteHoleVarLoc: Missing loc";
}

str getConcreteHoleName(appl(Production _prod, list[Tree] args)){
    return "<args[0].args[4].args[0]>";
}	

// The patterns callOrTree and reifiedType are ambiguous, therefore we need special treatment here.

//MuExp translateParsedConcretePattern(amb(set[Tree] alts), AType symbol) {
//   throw "translateParsedConcretePattern: ambiguous, <alts>";
//}
//
//default MuExp translateParsedConcretePattern(Tree c, AType symbol) {
//   //iprintln(c);
//   throw "translateParsedConcretePattern: Cannot handle <c> at <c@\loc>";
//}

bool isLayoutPat(Tree pat) = appl(Production::prod(Symbol::layouts(_), _, _), _) := pat;

//bool isSeparator(Tree pat, AType sep) = appl(Production::prod(sep, _, _), _) := pat;


//// Is a symbol an iterator type?
//
//bool isIterSymbol(\iter(Symbol symbol)) = true;
//bool isIterSymbol(\iter-star(Symbol symbol)) = true;
//bool isIterSymbol(\iter-seps(Symbol symbol, list[Symbol] separators)) = true;
//bool isIterSymbol(\iter-star-seps(Symbol symbol, list[Symbol] separators)) = true;
//default bool isIterSymbol(Symbol s) = false;
//
//// Is a symbol an iterator type with separators?
//bool isIterSymbolWithSeparator(\iter-seps(Symbol symbol, list[Symbol] separators)) = true;
//bool isIterSymbolWithSeparator(\iter-star-seps(Symbol symbol, list[Symbol] separators)) = true;
//default bool isIterSymbolWithSeparator(Symbol s) = false;

// What is is the minimal iteration count of a symbol?
int nIter(\iter(Symbol symbol)) = 1;
int nIter(\iter-star(Symbol symbol)) = 0;
int nIter(\iter-seps(Symbol symbol, list[Symbol] separators)) = 1;
int nIter(\iter-star-seps(Symbol symbol, list[Symbol] separators)) = 0;
default int nIter(Symbol s) { throw "Cannot determine iteration count: <s>"; }

// What is is the minimal iteration count of a pattern (as Tree)?
int nIter(Tree pat){
  if(t:appl(Production _prod, list[Tree] _args) := pat && isConcreteHole(t)){
     //varloc = getConcreteHoleVarLoc(t);
     //<fuid, pos> = getVariableScope("ConcreteVar", varloc);
     holeType = getConcreteHoleSymbol(t);
     if(isIterSymbolWithSeparator(holeType)){
        return nIter(holeType);
     } 
  }
  return 1;
}

// Is an appl node a concrete multivar?

bool isConcreteMultiVar(t:appl(Production prod, list[Tree] args)){
  return isConcreteHole(t) && isIterSymbol(getConcreteHoleSymbol(t));
}

default bool isConcreteMultiVar(Tree t) = false;

// Compute a list of lookaheads for a  list of patterns.
// Recall that a Lookahead is a tuple of the form <number-of-elements-following, number-of-multi-vars-following>

list[Lookahead] computeConcreteLookahead(list[Tree] pats){
    nElem = 0;
    nMultiVar = 0;
    
    rprops = for(Tree p <- reverse([p | Tree p <- pats])){
                 append <nElem, nMultiVar>;
                 if(isConcreteMultiVar(p)) {nMultiVar += 1; nElem += nIter(p);} else {nElem += 1;}
             };
    //println("result = <reverse(rprops)>");
    return reverse(rprops);
}

tuple[bool eq, int size] computeListMinSize(list[Pattern] pats){
    erase = {};
    no_multivar_seen = true;
    for(int i <- index(pats)){
        if(isMultiVar(pats[i])) no_multivar_seen = false;
        if(nIter(pats[i]) == 0){
                erase += i;
        }
   }
   return <no_multivar_seen, size(toSet(index(pats)) - erase)>;
}

tuple[bool eq, int size] computeConcreteListMinSize(list[Tree] pats, int delta){
    erase = {};
    only_empty_seen = true;
    no_multivar_seen = true;
    for(int i <- index(pats)){
        if(isConcreteMultiVar(pats[i])) no_multivar_seen = false;
        if(nIter(pats[i]) == 0){ 
            if(delta == 1){
                erase += i;
            } else if(delta == 2){
                erase += i - 1; 
                erase += i;
                if(only_empty_seen) erase += i + 1; // layout after first potentially empty multivar(s)
            } else {                                // Don't worry about out of range indices; they will just not be erased ;-)
                erase += i - 3; 
                erase += i - 2; 
                erase += i - 1;
                erase += i;
                if(only_empty_seen){                // layout and separator after first potentially empty multivar(s)
                    erase += i + 1;
                    erase += i + 2;
                    erase += i + 3;
                }
            }
        } else {
            if(i % delta == 0) only_empty_seen = false;
        }
   }
   return <no_multivar_seen, size(toSet(index(pats)) - erase)>;
}

MuExp translateConcreteListPat(p:appl(Production _prod, list[Tree] lpats), AType patType, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([]), int delta=1) {
    lookahead = computeConcreteLookahead(lpats); 
   
    npats = size(lpats);
    elmType = getIterElementType(subjectType);
   
    try {
        constantPat = translateConcretePatternAsConstant(p);
        return muIfExp(muMatch(subjectExp, muCon(constantPat)), trueCont, falseCont);
    } catch _: /* not a constant pattern, go on computing its translation */;
    
    loc fuid = topFunctionScope();
    subj = nextTmp("subject");
    subject = muTmpIValue(subj, fuid, subjectType);
    cursor = muTmpInt(subj + "_cursor", fuid);
    sublen = muTmpInt(subj + "_len", fuid);
    typecheckNeeded = !asubtype(patType, subjectType);

    int i = size(lpats) - 1;
    trueCont = muIfElse(muGreaterEqNativeInt(cursor, sublen), trueCont, failBefore(lpats, npats, btscopes, falseCont, concrete=true));
    while(i >= 0){
        trueCont = translatePatAsConcreteListElem(lpats[i], lookahead[i], subjectType, subject, sublen, cursor, i, btscopes, 
                                                            trueCont, 
                                                            failBefore(lpats, i, btscopes, falseCont, concrete=true),
                                                            restore=restore,
                                                            delta=delta);
        i -= delta;
    }
    
    <precise, minSize> = computeConcreteListMinSize(lpats, delta);
    size_test = precise ? muEqualNativeInt(sublen, muCon(minSize)) : muGreaterEqNativeInt(sublen, muCon(minSize));
    
    block = muBlock([ muConInit(sublen, muSize(subject, subjectType)),
                      muIfElse(size_test, 
                               trueCont,
                               falseCont
                              )
                    ]);

    code = muBlock([ *(subjectAssigned ? [muVarInit(subject, subjectExp)] : [muConInit(subject, subjectExp)]),   
                     muVarInit(cursor, muCon(0)), 
                     *(typecheckNeeded ? [muIfElse( muValueIsSubtypeOf(subject, subjectType),
                                                    block
                                                    , falseCont
                                                    )]                                                  
                                       : [ block ])
                     ]);
    //iprintln(code);
    return code;
}

MuExp translatePatAsConcreteListElem(t:appl(Production applProd, list[Tree] args), Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([]), int delta=1) {   
  	isLex = lex(_) := applProd.def;
    if(isConcreteHole(t)){
        varloc = getConcreteHoleVarLoc(t);
        varname = getConcreteHoleName(t);
        <fuid, pos> = isWildCard(varname) ? <|global-scope:///|, 0> : getVariableScope(varname, varloc);
        holeType = getConcreteHoleSymbol(t);
        if(isIterSymbol(holeType)){
            var = muVar(varname, fuid, pos, symbol2atype(holeType), patternVariableId());
            return translateMultiVarAsConcreteListElem(var, isDefinition(varloc), lookahead, subjectType, subject, sublen, cursor, posInPat, getEnter(t, btscopes), trueCont, falseCont, restore=restore, delta=delta);
     }
   }
   return translateApplAsConcreteListElem(t, lookahead, subjectType, subject, sublen, cursor, posInPat, btscopes, trueCont, falseCont, restore=restore, delta=delta);
}

MuExp translateMultiVarAsConcreteListElem(MuExp var, bool isDefinition, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int _posInPat, str enter, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([]), int delta=1) {
    fuid =  topFunctionScope();
    v = nextTmp("<unescapeAndStandardize(var.name)>_<abs(var.pos)>");
    startcursor = muTmpInt(v + "_start", fuid);
    savedcursor = muTmpInt(cursor.name + "_saved", fuid);
    len = muTmpInt(v + "_len", fuid);
    //var.atype = alist(avalue()); // = muVar(prettyPrintName("<name>"), fuid, pos, alist(avalue()));
    varPresent = !isWildCard(var.name);
    needsCheck = !asubtype(subjectType, var.atype);
    // The minimal length is determined by the variable and not by the subject: they may differ, e.g. `<A+ x>` in a list of type A*
    minLen = nIter(atype2symbol(var.atype))*delta;
    
    code = muBlock([]);
    if(lookahead.nMultiVar == 0 && !(varPresent && isUsed(var, trueCont) || needsCheck)){
        // The remaining list elements and separators, except the ones needed by the elements that follow, are for this variable.
        // N list elements come with N-1 separators, but len also includes the separators (delta - 1) after the last element.
        code = muBlock([ muComment("_ case"), muConInit(startcursor, cursor), 
                         muConInit(len, muAddNativeInt(muSubNativeInt(muSubNativeInt(sublen, startcursor), muCon(lookahead.nElem)), muCon(delta - 1))), 
                         muIfElse(muGreaterEqNativeInt(len, muCon(minLen)),
                                  muBlock([ muAssign(cursor, muAddNativeInt(startcursor, len)),
                                            muExists(enter, trueCont),
                                            falseCont   // There are no other lengths to try when a following element fails
                                          ]),
                                  falseCont)
                       ]);
                       
    } else {
        if(isDefinition || !varPresent){
           if(needsCheck && !varPresent){
                var.name = var.name + nextTmp();
           }
           asgCursor = muBlock([ muAssign(cursor, muAddNativeInt(startcursor, len)), trueCont ]);
           if(needsCheck){
                asgCursor =  muIf(muValueIsSubtypeOf(var, var.atype), asgCursor);
           }
           code = muBlock([ muConInit(startcursor, cursor),
                            
                            muForRangeInt(enter, len, minLen, delta, muAddNativeInt(muSubNativeInt(sublen, startcursor), muCon(delta - 1)), 
                                          muBlock([ restore,
                                                    *( (varPresent && isUsed(var, trueCont) || (needsCheck && !varPresent)) ? [muConInit(var, muConcreteSubList(subject, startcursor, len, muCon(delta)))] : [] ),
                                                    asgCursor
                                                  ]), 
                                          falseCont)
                          ]);
        } else {
           // The variable already has a value: only a sublist that is equal to that value can match.
           // The variable may also be declared but still be unset; then bind it here (and unset it again on failure).
           initialized = muTmpNative(v + "_initialized", fuid, nativeBool());
           savedvar = muTmpITree(v + "_savedvar", fuid);
           sublist = muTmpITree(v + "_sublist", fuid);
           code = muBlock([ muConInit(startcursor, cursor),
                            muConInit(savedvar, var),
                            muConInit(initialized, muIsInitialized(var)),
                            muForRangeInt(enter, len, minLen, delta, muAddNativeInt(muSubNativeInt(sublen, startcursor), muCon(delta - 1)), 
                                          muBlock([ restore,
                                                    muConInit(sublist, muConcreteSubList(subject, startcursor, len, muCon(delta))),
                                                    muIfElse(initialized, muBlock([]), muAssign(var, sublist)),
                                                    muIf(muConcreteListMatch(var, sublist, muCon(delta)),
                                                         muBlock([ muAssign(cursor, muAddNativeInt(startcursor, len)), trueCont ]))
                                                  ]),
                                          muBlock([ muAssign(var, savedvar), falseCont ]))
                          ]);
        }
   }
    if(needsCheck){
        code = muIfElse(muValueIsSubtypeOf(subject, var.atype), code, falseCont);
    }
    return code;
}


MuExp translatePatAsConcreteListElem(cc: char(int c), Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([]), int delta=1) {
   //lengthCheck = muLessNativeInt(cursor, sublen);            
   return muIfElse(muEqual(muCon(cc), muIterSubscript(subject, subjectType, cursor)),  // << add length check
                   muBlock([muIncNativeInt(cursor, muCon(delta)), trueCont ]),
                   falseCont);
}

default MuExp translateApplAsConcreteListElem(t:appl(Production prod, list[Tree] _args), Lookahead _lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int _posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([]), int delta=1) {
   loc fuid = topFunctionScope();
   lengthCheck = muLessNativeInt(cursor, sublen);
   subject_elm = muTmpITree(nextTmp("subject_elm"), fuid);
   if(!isEmpty(getResume(t, btscopes, concrete=true))){
        // Elements that follow t have moved the cursor when the next solution of t is tried
        startcursor = muTmpInt(nextTmp("<cursor.name>_start"), fuid);
        body = translateParsedConcretePattern(t, symbol2atype(prod.def), getIterElementType(subjectType), subject_elm, btscopes, 
                                              muBlock([ muAssign(cursor, muAddNativeInt(startcursor, muCon(delta))), trueCont ]), falseCont, restore=restore);
        return muIfElse(lengthCheck,
                        muBlock([ muConInit(startcursor, cursor), muConInit(subject_elm, muIterSubscript(subject, subjectType, startcursor)), body ]),
                        falseCont);
   }
   body = translateParsedConcretePattern(t, symbol2atype(prod.def), getIterElementType(subjectType), subject_elm, btscopes, trueCont, falseCont, restore=restore);                 
   return muIfElse(lengthCheck,
                   //muAndNativeBool(lengthCheck, muEqual(muCon(prod), muTreeGetProduction(muSubscript(subject, subjectType, muCon(posInPat))))),
                   muBlock([muConInit(subject_elm, muIterSubscript(subject, subjectType, cursor)), muIncNativeInt(cursor, muCon(delta)), body ]),
                   falseCont);
}
     
// ==== qualified name pattern ===============================================

MuExp inlineVar(MuExp var, MuExp replacement, MuExp cont){
    res = top-down-break visit(cont) { 
        case muAssign(MuExp v1, MuExp exp)  => muAssign(v1, inlineVar(var, replacement, exp))
        case muVarInit(MuExp v1, MuExp exp) => muVarInit(v1, inlineVar(var, replacement, exp))
        case muConInit(MuExp v1, MuExp exp) => muConInit(v1, inlineVar(var, replacement, exp))
        case muVarDecl(MuExp v1): ;
        case MuExp v1 => replacement when v1 is muVar, isSameVar(v1, var)
      };
    return res;
}

bool maybeUsedAsExternal(MuExp var, MuExp cont){
    return /muFun(_,_) := cont;
}

bool maybeAssignedTo(MuExp var, MuExp cont){
    visit(cont){
        case muAssign(MuExp v1, MuExp exp) : if(isSameVar(v1, var)) return true;
        case muVarInit(MuExp v1, MuExp exp) : if(isSameVar(v1, var)) return true;
        case muConInit(MuExp v1, MuExp exp) : if(isSameVar(v1, var)) return true;
    }
    return false;
}

bool inliningBlocked(MuExp var, MuExp trueCont) 
    = maybeUsedAsExternal(var, trueCont) || maybeAssignedTo(var, trueCont);

MuExp translatePat(p:(Pattern) `<QualifiedName name>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])){
   if(isWildCard("<name>")){
      return trueCont;
   }
   var = mkVar(prettyPrintName(name), name.src);
   if(isDefinition(name.src) && !subjectAssigned){
     //return inlineVar(var, subjectExp, trueCont);
     //return muValueBlock(abool(), [muVarDecl(var), inlineVar(var, subjectExp, trueCont)]);
     //return muValueBlock(abool(), [muVarInit(var, subjectExp), trueCont]);
     
     // Here is a counter example for which the code below fails.
     // A more precise maybeUsedAsExternal would help
     // See lang::rascal::tests::basic::CompilerIssues::QualifiedName for counter example
    
     if(inliningBlocked(var, trueCont)){ // we cannot inlineVar
         return muValueBlock(abool(), [muVarInit(var, subjectExp), trueCont]);
     } else {
        return muValueBlock(abool(), [muVarDecl(var), inlineVar(var, subjectExp, trueCont)]);
     }
     
   } else {
    return muIfElse(muIsInitialized(var), muIfElse(muMatch(var, subjectExp), trueCont, falseCont),
                                          muBlock([ muAssign(var, subjectExp), trueCont ]));
   }
} 

// ==== typed name pattern ====================================================
     
MuExp translatePat(p:(Pattern) `<Type tp> <Name name>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])){
   trType = translateType(tp);
   sizeCheck = isIterType(trType) ? muTreeListSize(subjectExp, subjectType) : muSize(subjectExp, subjectType);
   minSizeCheck = (AType::\iter(_) := trType || AType::\iter-seps(_,_) := trType) ? muGreaterEqNativeInt(sizeCheck, muCon(1)) : muCon(true); // TODO: more cases?

   if(!usingTypeParams()){
       if(asubtype(subjectType, trType)){
    	   if(isWildCard("<name>") || subjectAssigned){
    	      return trueCont;
    	   }
    	   ppname = prettyPrintName(name);
    	   <fuid, pos> = getVariableScope(ppname, name.src);
    	   var = muVar(prettyPrintName(name), fuid, pos, trType[alabel=ppname], patternVariableId());
    	   if(isSameVar(var, subjectExp)){
    	       return trueCont;
    	   } else {
    	       trueBranch = inliningBlocked(var, trueCont) ? muValueBlock(abool(), [muVarInit(var, subjectExp), trueCont])
    	                                                   : muValueBlock(abool(), [muVarDecl(var), inlineVar(var, subjectExp, trueCont)]);
    	       return muIfElse(minSizeCheck, trueBranch, falseCont);
    	   }
    	   //return var == subjectExp ? trueCont : muIfElse(minSizeCheck, trueBranch, falseCont);
       }
       precond = muAndNativeBool(inSignatureSection() ? muValueIsComparable(subjectExp, trType) : muValueIsSubtypeOf(subjectExp, trType), minSizeCheck);
       if(isWildCard("<name>") || subjectAssigned){
          return muIfElse(precond, trueCont, falseCont);
       }
       ppname = prettyPrintName(name);
       <fuid, pos> = getVariableScope(ppname, name.src);
       var = muVar(prettyPrintName(name), fuid, pos, trType[alabel=ppname], patternVariableId());
       if(isSameVar(var, subjectExp)){
            return muIfElse(precond, trueCont, falseCont);
       } else {
            trueBranch = inliningBlocked(var, trueCont) ? muValueBlock(abool(), [muVarInit(var, subjectExp), trueCont])
                                                        : muValueBlock(abool(), [muVarDecl(var), inlineVar(var, subjectExp, trueCont)]);
            return muIfElse(precond, trueBranch, falseCont);
       }
       //return var == subjectExp ? muIfElse(precond, trueCont, falseCont)
       //                         : muIfElse(precond, trueBranch, falseCont);
    } else {
    
        if(inSignatureSection()){
            precond = minSizeCheck; //muAndNativeBool(muMatchAndBind(subjectExp, trType), minSizeCheck);
            if(isWildCard("<name>") || subjectAssigned){
                return muIfElse(precond, trueCont, falseCont);
            }
            //return muIfElse(precond, trueCont, falseCont);
            ppname = prettyPrintName(name);
            <fuid, pos> = getVariableScope(ppname, name.src);
            var = muVar(prettyPrintName(name), fuid, pos, trType[alabel=ppname], patternVariableId());
            return isSameVar(var, subjectExp) ? muIfElse(precond, trueCont, falseCont)
                                              : muIfElse(precond, muBlock([muVarInit(var, subjectExp), trueCont]), falseCont);
        
        } else {
            precond = muAndNativeBool(muValueIsSubtypeOfInstantiatedType(subjectExp, trType), minSizeCheck);
            if(isWildCard("<name>") || subjectAssigned){
                return muIfElse(precond, trueCont, falseCont);
            }
            ppname = prettyPrintName(name);
            <fuid, pos> = getVariableScope(ppname, name.src);
            var = muVar(prettyPrintName(name), fuid, pos, trType[alabel=ppname], patternVariableId());
            if(isSameVar(var, subjectExp)){
                return muIfElse(precond, trueCont, falseCont);
            } else {
                trueBranch = maybeUsedAsExternal(var, trueCont) ? muValueBlock(abool(), [muVarInit(var, subjectExp), trueCont])
                                                                : muValueBlock(abool(), [muVarDecl(var), inlineVar(var, subjectExp, trueCont)]);
                return muIfElse(precond, trueBranch, falseCont);
            }
            //return var == subjectExp ? muIfElse(precond, trueCont, falseCont)
            //                         : muIfElse(precond, trueBranch, falseCont);
        }
    }
}  

// ==== reified type pattern ==================================================
//TODO
MuExp translatePat(p:(Pattern) `type ( <Pattern symbol> , <Pattern definitions> )`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {    
    throw "Not implemented";
    //return muApply(mkCallToLibFun("Library","MATCH_REIFIED_TYPE"), [muCon(symbol)]);
}

// ==== call or tree pattern ==================================================

// ---- backtracking scopes

str consLabel((Pattern) `<StringLiteral s>`) = "STR";
str consLabel((Pattern) `<QualifiedName s>`) = asJavaName(asUnqualifiedName("<s>"));
str consLabel((Pattern) `<Type tp> <Name nm>`) = asJavaName("<nm>");
default str consLabel(Pattern p) = "GEN";

BTSCOPES addBTScopes(p:(Pattern) `<Pattern expression> ( <{Pattern ","}* _> <KeywordArguments[Pattern] _> )`, str enter, BTSCOPES btscopes) {
    enterCall = "<enter>_CONS_<consLabel(expression)>";
    elems = callPatternElements(p);
    btscopes = addBTScopesSeq(elems, enterCall, btscopes);
    return setBTScope(p, enterCall, getResume(elems, btscopes), btscopes);
}

// The parts of a call pattern in the order in which they are matched: see translatePat below, the last keyword argument is matched first
list[Pattern] callPatternElements((Pattern) `<Pattern expression> ( <{Pattern ","}* arguments> <KeywordArguments[Pattern] keywordArguments> )`)
    = [ expression, 
        *[ pat | pat <- arguments ], 
        *(keywordArguments is \default ? reverse([ kwpat.expression | kwpat <- keywordArguments.keywordArgumentList ]) : []) 
      ];

MuExp translatePat(p:(Pattern) `<Pattern expression> ( <{Pattern ","}* arguments> <KeywordArguments[Pattern] keywordArguments> )`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
   loc fuid = topFunctionScope();
   subjectExpIsVar = isVarOrTmp(subjectExp);
   subject = subjectExpIsVar ? subjectExp : muTmpIValue(nextTmp("subject"), fuid, subjectType);
   contExp = trueCont;
   patType = getType(p);
   expType = getType(expression);
   
   if(isNonTerminalAType(subjectType) && !isNonTerminalAType(patType)){
        // A constructor of Tree, such as appl(prod, args), is matched against a nonterminal:
        // match the parse tree itself, instead of the AST arguments or list elements of the nonterminal
        subjectType = treeType;
   }
 
   elems = callPatternElements(p);
   
   if((KeywordArguments[Pattern]) `<OptionalComma _> <{KeywordArgument[Pattern] ","}+ keywordArgumentList>` := keywordArguments){
        AType kwAdtType = patType;
        if(acons(AType adt, _, _) := subjectType){
            kwAdtType = adt;
        } else if(isADTAType(subjectType)){
            kwAdtType = subjectType;
        } else if(acons(AType adt, _, _) := patType){
            kwAdtType = adt;
        }
        ielem = size(elems);
        for(kwarg <- keywordArgumentList){
            ielem -= 1;
            kwname = prettyPrintName(kwarg.name);
            kwDefiningModule = getKeywordFieldDefiningModule(kwAdtType, expType, unescape(kwname));
            contExp = translatePat(kwarg.expression, getType(kwarg.expression), muGetKwp(subject, subjectType, kwname, kwDefiningModule), btscopes, contExp, failBefore(elems, ielem, btscopes, falseCont), restore=restore);                 
        }
   }
   
   list[Pattern] lpats = [pat | pat <- arguments];   //TODO: should be unnnecessary
   MuExp body = contExp;
   MuExp code = muBlock([]);
   nonterminal_get_arg = isNonTerminalAType(patType);
   for(int i <- reverse(index(lpats))){
       MuExp arg_fail = failBefore(elems, i + 1, btscopes, falseCont); // elems starts with expression
      
       MuExp arg = nonterminal_get_arg
                 ? muPrim("nonterminal-get-arg", avalue(), [subjectType, aint()], [subject, muCon(i)], lpats[i].src)
                 : muSubscript(subject, subjectType, muCon(i))
                 ;
 
      // Check the argument type, needed to distinguish argument patterns like mucon({}) vs muCon([])
    
      MuExp arg_val = muTmpIValue(nextTmp("arg<i>_"), fuid, avalue());
      AType arg_type  = getType(lpats[i]);
      //TODO: can we really do without this code?
      // Replace all occurrences of the argument by the var representing its computed value
    //   body = visit(body){
    //     case m:muVar(str name, loc fuid, int pos, AType atype, IdRole idRole) => arg_val
    //          when name == arg_type.alabel, arg_type := atype, bprintln("<m> =\> <arg_val>")
    //   };
    //   iprintln(body);
      
      body = muBlock([ muVarInit(arg_val, arg),
                       muIfElse(muValueIsComparable(arg_val, arg_type), 
                                translatePat(lpats[i], getType(lpats[i]), arg_val, btscopes, body, arg_fail, restore=restore),
                                arg_fail)
                     ]);
   }
 
   
   subjectInit = subjectExpIsVar ? muBlock([]) : muConInit(subject, subjectExp);
   if(expression is qualifiedName){
      qname = "";
      if(expType.alabel?){
        qname = expType.alabel;
      } else if(overloadedAType(rel[loc, IdRole, AType] overloads) := expType,
                any(tp <- overloads<2>, tp.alabel?)){
        for(tp <- overloads<2>){
            if(tp.alabel?){
                qname = tp.alabel; break;
            }
        }
      } else {
        throw "Cannot get name in call pattern: <expType>";
      }
      fun_name = asUnqualifiedName(prettyPrintName(qname));
      code = muBlock([subjectInit, muIfElse(muHasNameAndArity(subjectType, expType, muCon(fun_name), size(lpats), subject), body, falseCont)]);
    //   iprintln(code);
      return code;
   } else if(expression is literal){ // StringConstant
      fun_name = prettyPrintName("<expression>"[1..-1]); //TODO escapes in string
      code = muBlock([subjectInit, muIfElse(muHasNameAndArity(subjectType, expType, muCon(fun_name), size(lpats), subject), body, falseCont)]);
    //   iprintln(code);
      return code;
    } else {
     fun_name_subject = muTmpIValue(nextTmp("fun_name_subject"), fuid, expType);
     code = muBlock([subjectInit,
                     muIfElse(muValueIsSubtypeOf(subject, anode([])),
                              muBlock([ muConInit(fun_name_subject, muPrim("get_anode_name", astr(), [anode([])], [subject], getLoc(expression))),
                                        translatePat(expression, expType, fun_name_subject, btscopes, 
                                                     muIfElse(muHasNameAndArity(subjectType, expType, fun_name_subject, size(lpats), subject), body, falseCont),  
                                                     falseCont,
                                                     subjectAssigned=false,
                                                     restore=restore)
                                  ]),
                               falseCont)
                    ]);         
   }
   return code;
}

 //MuExp translatePatKWArguments((KeywordArguments[Pattern]) ``, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([]))
 //   = trueCont;
 
 //MuExp translatePatKWArguments((KeywordArguments[Pattern]) `<KeywordArguments[Pattern] keywordArguments>`, AType _subjectType, MuExp subjectExp, BTSCOPES _btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false/*, MuExp restore=muBlock([])*/){
 //   code = trueCont;
 //   for(kwarg <- keywordArguments.keywordArgumentList){
 //       kwtype = getType(kwarg.expression);
 //       kwfield = "<kwarg.name>";
 //       code = muIfElse(muHasKwp(subjectExp, kwfield),
 //                       muIfElse(muEqual(muGetKwp(subjectExp, kwtype, kwfield), translate(kwarg.expression)), code, falseCont),
 //                       falseCont);
 //  }
 //  return code;
 //}

// ==== set pattern ===========================================================

// ---- backtracking scopes
    
BTSCOPES addBTScopes(p:(Pattern) `{<{Pattern ","}* _>}`, str enter, BTSCOPES btscopes){
    elems = analyzeSetPattern(p).toBeMatched;
    enterSet = "<enter>_SET";
    btscopes = addBTScopesSeq(elems, enterSet, btscopes, add=addBTScopesSetElem);
    return setBTScope(p, enterSet, getResume(elems, btscopes), btscopes);
}

// Every element of a set pattern loops over the elements (or subsets) of the subject. A pattern that is not a variable
// may have several solutions for one element of the subject; otherwise resume at the next element of the subject.

BTSCOPES addBTScopesSetElem(Pattern p, str enter, BTSCOPES btscopes){
    if(isMultiVar(p) || p is qualifiedName || p is typedVariable) return setLoop(p, enter + varSuffix(p), btscopes);
    btscopes = addBTScopes(p, enter + nextTmp("_ELEM"), btscopes);
    return isEmpty(getResume(p, btscopes)) ? setResume(p, setElemLabel(p, btscopes), btscopes) : btscopes;
}

// Label of the loop over the elements of the subject
str setElemLabel(Pattern p, BTSCOPES btscopes) = "<getEnter(p, btscopes)>_SET_ELM";

str varSuffix((Pattern) `<QualifiedName name>`)  = nameSuffix("VAR", name);
str varSuffix((Pattern) `<Type _> <Name name>`)  = nameSuffix("VAR", name);
str varSuffix((Pattern) `<QualifiedName name>*`) = nameSuffix("MVAR", name);
str varSuffix((Pattern) `*<Name name>`)          = nameSuffix("MVAR", name);
str varSuffix((Pattern) `*<Type _> <Name name>`) = nameSuffix("MVAR", name);

// ---- translate set pattern

MuExp translatePat(p:(Pattern) `{<{Pattern ","}* pats>}`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
    return translateSetPat(p, subjectType, subjectExp, btscopes, trueCont, falseCont/*, subjectAssigned=subjectAssigned*/);
}
// Translate patterns as element of a set pattern

MuExp translatePatAsSetElem(p:(Pattern) `<QualifiedName name>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont/*, MuExp restore=muBlock([])*/) {
    return translateVarAsSetElem(mkVar(p), isDefinition(p), p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont/*, restore=restore*/);
}

MuExp translatePatAsSetElem(p:(Pattern) `<Type tp> <Name name>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont/*, MuExp restore=muBlock([])*/) {
    return translateVarAsSetElem(mkVar(p), isDefinition(p), p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont/*, restore=restore*/);
}

MuExp translateVarAsSetElem(MuExp var, bool isDefinition, loc patloc, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont/*, MuExp restore=muBlock([])*/) {
   fuid = topFunctionScope();
   elem = muTmpIValue(nextTmp("elem"), fuid, elmType);
   varPresent = !isWildCard(var.name);
   needsCheck = !asubtype(elmType, var.atype);
   
   if(!varPresent){
        var.name = var.name + nextTmp();
   }
   
   my_btscope = btscopes[patloc];
   code = muBlock([]);
  
   if(!varPresent && !needsCheck){
       code = muForAll(my_btscope.enter, elem, aset(elmType), prevSubject,
                       muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, elem], patloc)),
                                 trueCont
                               ]),
                       falseCont); //muBlock([]));     
   } else {
	   trueBlock = muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, var], patloc)),
                             trueCont
                           ]);
	   if(isDefinition){
	       needInit = isUsed(var, trueCont) || !last;
	       body = muBlock([ *(needInit  ? [muVarInit(var, elem)] : []),
                            trueBlock
                          ]);
	       if(needsCheck){
    	      body = muIf(muValueIsSubtypeOf(elem, var.atype), body);
    	   }     
    	   code = muForAll(my_btscope.enter, elem, aset(elmType), prevSubject, body, falseCont); //muBlock([]));                           
	   } else {
	       code = muForAll(my_btscope.enter, elem, aset(elmType), prevSubject,
	                       muIfElse(muIsInitialized(var), muIf(muEqual(elem, var), trueBlock),
	                                                      muBlock([ muAssign(var, elem), trueBlock ])),
	                       falseCont); //muBlock([]));
	   }
   }
   
   
   return muIfElse(//last ? muEqualNativeInt(muSize(prevSubject, aset(elmType)), muCon(1)) 
                            muGreaterEqNativeInt(muSize(prevSubject, aset(elmType)), muCon(1)), 
                   code //muBlock([ code, falseCont ])
                   , falseCont
                   );
} 

MuExp translatePatAsSetElem(p:(Pattern) `<QualifiedName name>*`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
    if("<name>" == "_"){
        return translateMultiVarAsSetElem(mkVar(p), false, p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont);
    }
    return translateMultiVarAsSetElem(mkVar(p), isDefinition(name.src), p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont);  
}

MuExp translatePatAsSetElem(p:(Pattern) `*<Name name>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
    if("<name>" == "_"){
        return translateMultiVarAsSetElem(mkVar(p), false, p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont);
    }
    return translateMultiVarAsSetElem(mkVar(p), isDefinition(name.src), p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont); 
}
 
MuExp translatePatAsSetElem(p:(Pattern) `*<Type tp> <Name name>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
   if("<name>" == "_"){
    return translateMultiVarAsSetElem(mkVar(p), false, p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont);
   }
   
   return translateMultiVarAsSetElem(mkVar(p), true, p.src, last, elmType, subject, prevSubject, btscopes, trueCont, falseCont);
}

MuExp translateMultiVarAsSetElem(MuExp var, bool isDefinition, loc patsrc, bool _last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
   fuid = topFunctionScope();
   elem = muTmpIValue(nextTmp("elem"), fuid, aset(var.atype));
  
   my_btscope = btscopes[patsrc];
   code = muBlock([]);

   varPresent = !isWildCard(var.name); 
   needsCheck = !asubtype(aset(elmType), var.atype);
   
   if(!varPresent){
        var.name = var.name + nextTmp();
   }
  
   if(!varPresent && !needsCheck){
        code = muForAll(my_btscope.enter, elem, aset(elmType), muPrim("subsets", aset(elmType), [aset(elmType)], [prevSubject], patsrc),
                        muBlock([ muConInit(subject, muPrim("subtract", aset(elmType), [aset(elmType), aset(elmType)], [prevSubject, elem], patsrc)),
                                  trueCont
                                ]),
                        falseCont);
                      
    } else {
        if(isDefinition || !varPresent){
            asgSubject =  muBlock([ muConInit(subject, muPrim("subtract", aset(elmType), [aset(elmType), aset(elmType)], [prevSubject, elem], patsrc)),
                                    trueCont
                                  ]);
           
            if(needsCheck){
                asgSubject =  muIf(muValueIsSubtypeOf(var, var.atype), asgSubject);
            }
            code = muForAll(my_btscope.enter, elem, aset(elmType), muPrim("subsets", aset(elmType), [aset(elmType)], [prevSubject], patsrc),
                            muBlock([ muVarInit(var, elem),
                                      asgSubject
                                    ]),
                            falseCont);
        } else {
            trueBlock = muBlock([ muConInit(subject, muPrim("subtract", aset(elmType), [aset(elmType), aset(elmType)], [prevSubject, elem], patsrc)),
                                  trueCont
                                 ]);
            initialized = muTmpBool("initialized", fuid);   
                 
            asgVar = muBlock([ muAssign(var, elem), trueBlock]);
            if(needsCheck){
                asgVar =  muIf(muValueIsSubtypeOf(var, var.atype), asgVar);
            }
            code = muBlock([ muConInit(initialized, muIsInitialized(var)),
                             muForAll(my_btscope.enter, elem, aset(elmType), muPrim("subsets", aset(elmType), [aset(elmType)], [prevSubject], patsrc),
                                      muBlock([ muIfElse(initialized, muIf(muEqual(elem, var),  trueBlock),
                                                                      asgVar)
                                              ]),
                                      falseCont)
                          ]);
        }
    }
    
    //if(needsCheck){
    //    code = muIfElse(muValueIsSubtypeOf(prevSubject, aset(elmType)), 
    //                    code
    //                    , falseCont
    //                );
    //} 
        
   return code;
}

MuExp translatePatAsSetElem(p:(Pattern) `+<Pattern argument>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
  throw "splicePlus pattern <p>";
}   

MuExp translatePatAsSetElem(p:(Pattern) `<Name name> : <Pattern pattern>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) { 
    loc fuid = topFunctionScope();
    elem = muTmpIValue(nextTmp("elem"), fuid, elmType);
    var = mkVar(p);
    varPresent = !isWildCard(var.name);
    needsCheck = !asubtype(elmType, var.atype);
    if(!varPresent){
        var.name = var.name + nextTmp();
    }
    
    asgVar = trueCont;
    if(varPresent){
        asgVar = muBlock([ muAssign(var, elem), trueCont]);
        if(needsCheck){
            asgVar =  muIf(muValueIsSubtypeOf(var, var.atype), asgVar);
        }
    }
    // TODO length check?
    forAll_scope = setElemLabel(p, btscopes);
    code = muForAll(forAll_scope, elem, aset(elmType), prevSubject,
                    translatePat(p, elmType, elem, btscopes, 
                        muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, elem], p.src)),
                                  asgVar
                                ]),            
                        muFail(forAll_scope)
                        ),
                    falseCont);
    return code;
} 

MuExp translatePatAsSetElem(p:(Pattern) `<Type tp> <Name name> : <Pattern pattern>`, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {
    loc fuid = topFunctionScope();
    elem = muTmpIValue(nextTmp("elem"), fuid, elmType);
    var = mkVar(p);
    varPresent = !isWildCard(var.name);
    needsCheck = !asubtype(elmType, var.atype);
    if(!varPresent){
        var.name = var.name + nextTmp();
    }
    
    asgVar = trueCont;
    if(varPresent){
        asgVar = muBlock([ muAssign(var, elem), trueCont]);
        if(needsCheck){
            asgVar =  muIf(muValueIsSubtypeOf(var, var.atype), asgVar);
        }
    }
    // TODO length check?
    forAll_scope = setElemLabel(p, btscopes);
    code = muForAll(forAll_scope, elem, aset(elmType), prevSubject,
                    translatePat(p, elmType, elem, btscopes, 
                        muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, elem], p.src)),
                                  asgVar
                                ]),            
                        muFail(forAll_scope)
                        ),
                    falseCont);
    return code;
}  

default MuExp translatePatAsSetElem(Pattern p, bool last, AType elmType, MuExp subject, MuExp prevSubject, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont) {

//TODO: take last element into account
  try {
        pcon = muCon(translatePatternAsConstant(p));
        return muIfElse(muPrim("in", abool(), [elmType, aset(elmType)], [pcon, prevSubject], p.src),
                        muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, pcon], p.src)),
                                  trueCont ]),
                        falseCont);                            
  } catch: {
        loc fuid = topFunctionScope();
        elem = muTmpIValue(nextTmp("elem"), fuid, elmType);
        // TODO length check?
        forAll_scope = setElemLabel(p, btscopes);
        code = muForAll(forAll_scope, elem, aset(elmType), prevSubject,
                        translatePat(p, elmType, elem, btscopes, 
                            muBlock([ muConInit(subject, muPrim("delete", aset(elmType), [aset(elmType), elmType], [prevSubject, elem], p.src)),
                                      trueCont ]),            
                            muFail(forAll_scope, comment="default set elem")
                            ),
                        falseCont);
        return code;
  }
}

/*
 * Get the name of a pattern at position k, when no name, return "_<k>".
 */
private str getName(Pattern pat, int k){
  if(pat is splice){
     arg = pat.argument;
     return arg is qualifiedName ? prettyPrintName(arg.qualifiedName) : prettyPrintName(arg.name);
  } else if(pat is multiVariable){
    return prettyPrintName(pat.qualifiedName); 
  } else if(pat is qualifiedName){
    return prettyPrintName(pat.qualifiedName);  
  } else if(pat is typedVariable){
    return prettyPrintName(pat.name);
  } else {
    return "_<k>";
  } 
}

private bool isDefinition(Pattern pat){
  if(pat is splice){
     return isDefinition(pat.argument);
  } else if(pat is multiVariable){
    return isWildCard("<pat.qualifiedName>")|| isDefinition(pat.qualifiedName.src); 
  } else if(pat is qualifiedName){
    return isWildCard("<pat>") || isDefinition(pat.qualifiedName.src);  
  } else if(pat is typedVariable){
    return true;
  } else 
    return false;
}

private bool isDefinedOutsidePat(loc def, Pattern container){
    try {
        defined = getDefinition(def); 
        return !isContainedIn(defined, container.src);     // TODO: adapt
    } catch: {
         return false;
    }
}

private bool allVarsDefinedOutsidePat(Pattern pat, Pattern container){
  if(pat is splice){
     return allVarsDefinedOutsidePat(pat.argument, container);
  } else if(pat is multiVariable){
        if(isWildCard("<pat.qualifiedName>")) return false;
        return isDefinedOutsidePat(pat.qualifiedName.src, container);
  } else if(pat is qualifiedName){
        if(isWildCard("<pat>")) return false;
        return isDefinedOutsidePat(pat.qualifiedName.src, container);  
  } else if(pat is typedVariable){
    return false;
  } else {
    bool found = true;
    visit(pat){
        case (Pattern) `<QualifiedName qualifiedName>`:  found = found && isDefinedOutsidePat(qualifiedName.src, container);
        case (Pattern) `<QualifiedName qualifiedName>*`: found = found && isDefinedOutsidePat(qualifiedName.src, container);
    }
    return found;
    }
}

private MuExp mkVar(Pattern pat){
   if(pat is splice){
     tp = getType(pat);
     return mkVar(pat.argument);
  } else if(pat is multiVariable){
        if(isWildCard("<pat.qualifiedName>")){
            return muVar("<pat.qualifiedName>", topFunctionScope(), -1, avalue(), patternVariableId());
        } else {
            return mkVar("<pat.qualifiedName>", pat.qualifiedName.src);
        }
  } else if(pat is qualifiedName){
        if(isWildCard("<pat>")){
             return muVar("<pat>", topFunctionScope(), -1, avalue(), patternVariableId());
        } else {
            return mkVar("<pat>", pat.src);
        }
  } else if(pat is typedVariable){
        if(isWildCard("<pat.name>")){
             return muVar("<pat.name>", topFunctionScope(), -1, getType(pat.name), patternVariableId());
         } else {
            return mkVar("<pat.name>", pat.name.src);
         }
  } else if(pat is variableBecomes){
        if(isWildCard("<pat.name>")){
             return muVar("<pat.name>", topFunctionScope(), -1, avalue(), patternVariableId());
        } else {
            return mkVar("<pat.name>", pat.name.src);
        }
  } else if(pat is typedVariableBecomes){
        if(isWildCard("<pat.name>")){
            return muVar("<pat.name>", topFunctionScope(), -1, getType(pat.name), patternVariableId());
        } else {
            return mkVar("<pat.name>", pat.name.src);
        }
  } else
    throw "mkVar: <pat>";
}

//private MuExp mkVar(Tree pat){
//    if(pat has name){
//        return mkVar("<pat.name>", pat.name@\loc);
//    }
//    throw "mkVar: no name field found in <pat>";
//}

tuple[list[MuExp] literals, list[Pattern] toBeMatched, list[Pattern] vars, list[Pattern] multiVars, int leftMostVar] analyzeSetPattern(p:(Pattern) `{<{Pattern ","}* pats>}`){
   list[Pattern] lpats = [pat | pat <- pats]; // TODO: unnnecessary

   /* collect literals and already defined vars/multivars; also remove patterns with duplicate names */
   fixedLiterals = [];                  // constant elements in the set pattern
   list[Pattern] toBeMatchedPats = [];  // the list of patterns that will ultimately be matched
   fixedVars = [];                      // var pattern elements with already (previosuly) defined value
   fixedMultiVars = [];                 // multi-var pattern elements with already (previosuly) defined value
   int leftMostVar = -1;                // index of leftmost multi-variable
   
    outer: for(int i <- index(lpats)){
              pat = lpats[i];
              str name = getName(pat, i);
              if(!isWildCard(name)){
                  for(int j <- [0 .. i]){
                      if(getName(lpats[j], j) == name){
                         continue outer;
                      }
                  }
              }
              if(pat is literal){
                fixedLiterals += isConstant(pat.literal) ? muCon(getLiteralValue(pat.literal)) : translate(pat.literal);
              } else if(pat is splice || pat is multiVariable){
                if(allVarsDefinedOutsidePat(pat, p)){
                    fixedMultiVars += pat;
                } else {
                    if(leftMostVar == -1) leftMostVar = size(toBeMatchedPats);
                    toBeMatchedPats += pat;
                }
              } else if(pat is qualifiedName){
                if(allVarsDefinedOutsidePat(pat, p)){
                    fixedVars += pat;
               } else {
                    if(leftMostVar == -1) leftMostVar = size(toBeMatchedPats);
                    toBeMatchedPats += pat;               
                }
              } else if(pat is typedVariable){
                    if(leftMostVar == -1) leftMostVar = size(toBeMatchedPats);
                    toBeMatchedPats += pat;
              } else { 
                try {
                    fixedLiterals += muCon(translatePatternAsConstant(pat));
                } catch: {
                    toBeMatchedPats += pat;
                }
              }
           } 
   return <fixedLiterals, toBeMatchedPats, fixedVars, fixedMultiVars, leftMostVar>;
}

/*
 * Translate a set pattern: 
 * - since this is a set, for patterns with the same name, duplicates are removed.
 * - all literal patterns are separated
 * - all other patterns are compiled in order
 * - if the last pattern is a multi-variable it is treated specially.
 * Note: there is an unused optimization here: if the last multi-var in the pattern is followed by other patterns
 * AND these patterns do not refer to that variable, then the multi-var can be moved to the end of the pattern.
*/

MuExp translateSetPat(p:(Pattern) `{<{Pattern ","}* _>}`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont/*, bool subjectAssigned=false*/) {
    //iprintln(btscopes);
    try {
        constantPat = translatePatternAsConstant(p);
        return muIfExp(muEqual(subjectExp, muCon(constantPat)), trueCont, falseCont);
    } catch _: /* not a constant pattern */;
    
   elmType = avalue();
   if(aset(tp) := subjectType && tp != avoid()) elmType = tp;
   // The value of a subject that is not of a set type (e.g., value) may be something else than a set
   subjectIsSet = aset(_) := subjectType;
   typecheckNeeded = !subjectIsSet || !asubtype(getType(p), subjectType);
   
   fixedLiterals = [];                  // constant elements in the set pattern
   list[Pattern] toBeMatchedPats = [];  // the list of patterns that will ultimately be matched
   list[Pattern] fixedVars = [];        // var pattern elements with already (previosuly) defined value
   list[Pattern] fixedMultiVars = [];   // multi-var pattern elements with already (previosuly) defined value
   int leftMostVar = -1;                // index of leftmost multi-variable
   
   <fixedLiterals, toBeMatchedPats, fixedVars, fixedMultiVars, leftMostVar> = analyzeSetPattern(p);
   rightMostPat = size(toBeMatchedPats) - 1;
   
   loc fuid = topFunctionScope();
   subject = muTmpIValue(nextTmp("subject"), fuid, subjectType); // <<< type?
   fixed = muTmpIValue(nextTmp("fixed"), fuid, subjectType);     // <<<
   subjects = [ muTmpIValue(nextTmp("subject"), fuid, subjectType) | int _ <- reverse(index(toBeMatchedPats)) ];
   
   MuExp fixedParts = muCon({con | muCon(value con) <- fixedLiterals });
    
   for(vp <- fixedVars){
       fixedParts = muPrim("add", aset(elmType), [aset(elmType), elmType], [fixedParts, mkVar(vp)], p.src);
   }
   for(vp <- fixedMultiVars){
       fixedParts = muPrim("add", aset(elmType), [aset(elmType), aset(elmType)], [fixedParts, mkVar(vp)], p.src);
   }
   subject_minus_fixed = muPrim("subtract", aset(elmType), [aset(elmType), aset(elmType)], [subject, fixed], p.src);
   
   MuExp setPatTrueCont =
        isEmpty(subjects) ? ( ( isEmpty(fixedLiterals) && isEmpty(fixedVars) && isEmpty(fixedMultiVars) )
                            ? muIfExp(muEqualNativeInt(muSize(subject, aset(avalue())), muCon(0)), trueCont,  falseCont)
                            : muIfExp(muEqualNativeInt(muSize(subject_minus_fixed, aset(avalue())), muCon(0)), trueCont, falseCont)
                            )
                          : muIfExp(muEqualNativeInt(muSize(subjects[-1], aset(avalue())), muCon(0)), trueCont,  failBefore(toBeMatchedPats, size(toBeMatchedPats), btscopes, falseCont, comment="set pat3"))
                          ;
   //iprintln(setPatTrueCont);
   for(int i <- reverse(index(toBeMatchedPats))){
      pat = toBeMatchedPats[i];
      isRightMostPat = (i == rightMostPat);
      currentSubject = subjects[i];
      previousSubject = (i == 0) ? subject : subjects[i-1];
      resumePrevious = failBefore(toBeMatchedPats, i, btscopes, falseCont, comment="set pat4");
      setPatTrueCont = translatePatAsSetElem(pat, isRightMostPat, elmType, currentSubject, previousSubject, btscopes, setPatTrueCont, resumePrevious);
   }
   
   block = muBlock([]);
   if(isEmpty(fixedLiterals) && isEmpty(fixedVars) && isEmpty(fixedMultiVars)){
        block = setPatTrueCont;
   } else {
        block = muBlock([ muConInit(fixed, fixedParts),
                          muIfElse(muPrim("subset", aset(elmType), [aset(elmType), aset(elmType)], [fixed, subject], p.src),
                                   muBlock([ *(leftMostVar <= 0 ? [muAssign(subject, subject_minus_fixed)] : [muConInit(subjects[leftMostVar-1], subject)]),
                                             setPatTrueCont]),
                                   falseCont)
                        ]);
   }
   //iprintln(block);
   code = muBlock([ muVarInit(subject, subjectExp),
                    *( typecheckNeeded ? [muIfElse( muValueIsSubtypeOf(subject, subjectIsSet ? subjectType : aset(avalue())),
                                                    block
                                                    , falseCont
                                                    )
                                         ]
                                       : [ block ])
                   ,  *[] //*( noSequentialExit(block) ? [] : [falseCont] )
                       ]);
    return code;
}

// ==== tuple pattern =========================================================

// ---- backtracking scopes

BTSCOPES addBTScopes(p:(Pattern) `\<<{Pattern ","}* pats>\>`, str enter, BTSCOPES btscopes) {
    lpats = [pat | pat <- pats];
    enterTuple = "<enter>_TUPLE";
    btscopes = addBTScopesSeq(lpats, enterTuple, btscopes);
    return setBTScope(p, enterTuple, getResume(lpats, btscopes), btscopes);
}

// ---- translate tuple pattern

MuExp translatePat(p:(Pattern) `\<<{Pattern ","}* pats>\>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
    try {
        constantPat = translatePatternAsConstant(p);
        return muIfExp(muEqual(subjectExp, muCon(constantPat)), trueCont, falseCont);
    } catch _: /* not a constant pattern */;
    
    lpats = [pat | pat <- pats];   //TODO: should be unnnecessary
    elmTypes = [getType(pat) | pat <- lpats];
    patType = atuple(atypeList(elmTypes));
    
    loc fuid = topFunctionScope();
    subject = muTmpIValue(nextTmp("tuple_subject"), fuid, subjectType);
    
    body = trueCont;
    for(int i <- reverse(index(lpats))){
        body = translatePat(lpats[i], elmTypes[i], muSubscript(subject, subjectType, muCon(i)), btscopes, body, failBefore(lpats, i, btscopes, falseCont));
    }
    code = [ muConInit(subject, subjectExp), muIfElse(muHasTypeAndArity(patType, size(lpats), subject), body, falseCont)];
    return muBlock(code);
}

// ==== list pattern ==========================================================

//  List pattern [L0, L1, ..., Ln]
//                                                 +-----------+
//            +----------------------------------->| falseCont |
//            |                                    +-----------+
//            |
//        +--F--+----------------------------------------------+
//        |     |                                              |
//  ----->| L0  R <------+                                     |
//        |     |        |                                     |
//        |-----+        |                                     |
//        |  |        +--F--+-------------------------------+  |
//        |  |        |     |                               |  |
//        |  +------->| L1  R <------+                      |  |
//        |           |     |        |                      |  |
//        |           +-----+        |                      |  |
//        |           |  |           |                      |  |
//        |           |  |    ...    |                      |  |
//        |           |  |        +--F--+----------------+  |  |
//        |           |  |        |     |                |  |  |
//        |           |  +------->| Ln  R <------+       |  |  |
//        |           |           |     |        |       |  |  |
//        |           |           +-----+        |       |  |  |
//        |           |           |  |           |       |  |  |
//        |           |           |  |     +-----F----+  |  |  |
//        |           |           |  +---->| trueCont |  |  |  |
//        |           |           |        +----------+  |  |  |
//        |           |           +----------------------+  |  |
//        |           |                                     |  |
//        |           +-------------------------------------+  |
//        |                                                    |
//        +----------------------------------------------------+    

// ---- backtracking scopes

BTSCOPES addBTScopes(p:(Pattern) `[<{Pattern ","}* pats>]`, str enter, BTSCOPES btscopes){
    lpats = [pat | pat <- pats];
    enterList = "<enter>_LIST";
    btscopes = addBTScopesSeq(lpats, enterList, btscopes, add=addBTScopesListElem);
    return setBTScope(p, enterList, getResume(lpats, btscopes), btscopes);
}

BTSCOPES addBTScopesListElem(Pattern p, str enter, BTSCOPES btscopes)
    = isMultiVar(p) ? setLoop(p, enter + varSuffix(p), btscopes) : addBTScopes(p, enter, btscopes);

str nameSuffix(str s, Tree name){
    sname = "<name>";
    return isWildCard(sname) ? "_<s>" : "_<s><unescapeAndStandardize(sname)>";
}

// ---- translate list pattern

MuExp translatePat(p:(Pattern) `[<{Pattern ","}* pats>]`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])){
    return translateListPat(p, subjectType, subjectExp, btscopes, trueCont, falseCont, subjectAssigned=subjectAssigned, restore=restore);
}

MuExp translateListPat(p:(Pattern) `[<{Pattern ","}* pats>]`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])){
    //iprintln(pats);
    //iprintln(btscopes);
    lpats = [pat | Pattern pat <- pats];   //TODO: should be unnnecessary
    lookahead = computeLookahead(lpats);  
   
    npats = size(lpats);
    elmType = avalue();
    if(alist(tp) := subjectType && tp != avoid()){
    	elmType = tp;
    }
    try {
        constantPat = translatePatternAsConstant(p);
        return muIfExp(muEqual(subjectExp, muCon(constantPat)), trueCont, falseCont);
    } catch _: /* not a constant pattern, go on computing its translation */;
    
    loc fuid = topFunctionScope();
    subj = nextTmp("subject");
    subject = muTmpIValue(subj, fuid, alist(elmType));
    cursor = muTmpInt(subj + "_cursor", fuid);
    sublen = muTmpInt(subj + "_len", fuid);
    typecheckNeeded = asubtype(getType(p), subjectType);
      
    trueCont = muIfElse(muEqualNativeInt(cursor, sublen), trueCont, failBefore(lpats, npats, btscopes, falseCont, comment="list match1"));
    for(i <- reverse(index(lpats))){
        trueCont = translatePatAsListElem(lpats[i], lookahead[i], subjectType, subject, sublen, cursor, i, btscopes, 
                                                    trueCont, 
                                                    failBefore(lpats, i, btscopes, falseCont),
                                                    restore=restore);
    }
    
    body = trueCont;
    <precise, minSize> = computeListMinSize(lpats);
    
    size_test = precise ? muEqualNativeInt(sublen, muCon(minSize)) : muGreaterEqNativeInt(sublen, muCon(minSize));
    
    block = muBlock([ muConInit(sublen, muSize(subject, alist(elmType))),
                      muIfElse(size_test, 
                               body,
                               falseCont
                              )
                    ]);
    // The value of a subject that is not of a list type (e.g., value) may be something else than a list:
    // check that before it is used as a list
    subjectIsList = alist(_) := subjectType;
    listExp = subjectIsList ? subjectExp : muTmpIValue(nextTmp("subject_val"), fuid, subjectType);
    if(!subjectIsList) typecheckNeeded = false;
    
    code = muBlock([ *(subjectAssigned ? [muVarInit(subject, listExp)] : [muConInit(subject, listExp)]),   
                     muVarInit(cursor, muCon(0)), 
                     *(typecheckNeeded ? [muIfElse( muValueIsSubtypeOf(subject, subjectType),
                                                    block
                                                    , falseCont
                                                    )]                                                  
                                       : [ block ])
                     ]);
    if(!subjectIsList){
        code = muBlock([ muConInit(listExp, subjectExp),
                         muIfElse(muValueIsSubtypeOf(listExp, alist(avalue())), code, falseCont)
                       ]);
    }
    //iprintln(code);
    return code;
}

//bool isMultiVar(p:(Pattern) `<QualifiedName name>*`) = true;
//bool isMultiVar(p:(Pattern) `*<Type tp> <Name name>`) = true;
//bool isMultiVar(p:(Pattern) `*<Name name>`) = true;
//default bool isMultiVar(Pattern p) = false;
//
//bool isAnonymousMultiVar(p:(Pattern) `_*`) = true;
//bool isAnonymousMultiVar(p:(Pattern) `*<Type tp> _`) = true;
//bool isAnonymousMultiVar(p:(Pattern) `*_`) = true;
//default bool isAnonymousMultiVar(Pattern p) = false;
//
//bool isAnonymousVar(p:(Pattern) `_`) = true;
//bool isAnonymousVar(p:(Pattern) `<Type tp> _`) = true;
//default bool isAnonymousVar(Pattern p) = false;

int nIter(p:(Pattern) `<QualifiedName name>*`) = 0;
int nIter(p:(Pattern) `*<Type tp> <Name name>`) = 0;
int nIter(p:(Pattern) `*<Name name>`) = 0;
default int nIter(Pattern p) { throw "Cannot determine iteration count: <p>"; }

// Lookahead information for a specific position in a list pattern
// nElem = the number of pattern elements following this position that are not multivars
// nMultiVar = the number of multivars following this position

alias Lookahead = tuple[int nElem, int nMultiVar];

list[Lookahead] computeLookahead(list[Pattern] pats){
    nElem = 0;
    nMultiVar = 0;
    rprops = for(Pattern p <- reverse([p | Pattern p <- pats])){
                 append <nElem, nMultiVar>;
                 if(isMultiVar(p)) nMultiVar += 1; else nElem += 1;
             };
    return reverse(rprops);
}

str isLast(Lookahead lookahead) = lookahead.nMultiVar == 0 ? "LAST_" : "";

MuExp translatePatAsListElem(p:(Pattern) `<QualifiedName name>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    if(isWildCard("<name>")){
       return muIfElse(muLessNativeInt(cursor, sublen),
                       muBlock([ muIncNativeInt(cursor, muCon(1)), 
                                 trueCont
                               ]),
                       falseCont);
    }
    var = mkVar(prettyPrintName(name), name.src);
    if(isDefinition(name.src)){
        return muIfElse(muLessNativeInt(cursor, sublen),
                        muBlock([ muVarInit(var, muSubscript(subject, subjectType, cursor)),
                                  muIncNativeInt(cursor, muCon(1)), 
                                  trueCont
                                ]),
                       falseCont);
                  
    } else {
        return muIfElse(muLessNativeInt(cursor, sublen),
                        muIfElse(muIsInitialized(var), 
                                 muIfElse(muEqual(var, muSubscript(subject, subjectType, cursor)),
                                          muBlock([ muIncNativeInt(cursor, muCon(1)), 
                                                    trueCont
                                                  ]),
                                          falseCont),
                                 muBlock([ muAssign(var, muSubscript(subject, subjectType, cursor)), 
                                           muIncNativeInt(cursor, muCon(1)), 
                                           trueCont
                                         ])),
                        falseCont);
    }
} 

MuExp translatePatAsListElem(p:(Pattern) `<Type tp> <Name name>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
   trType = translateType(tp);
   lengthCheck = muLessNativeInt(cursor, sublen);
   check = lengthCheck;
   if(!asubtype(subjectType, alist(trType))){
        check = muAndNativeBool(lengthCheck, muValueIsComparable(muSubscript(subject, subjectType, cursor), trType));
   }
   code = muBlock([]);
   if(isWildCard("<name>")){
      code = muIfElse(check, muBlock([ muIncNativeInt(cursor, muCon(1)), trueCont ]),
                             falseCont);
   } else {
       var = mkVar(prettyPrintName(name), name.src);
       var.atype = getType(tp);
       
       code = muIfElse(check, muBlock([ muVarInit(var, muSubscript(subject, subjectType, cursor)), muIncNativeInt(cursor, muCon(1)), trueCont ]),
                              falseCont);
   }
   return code;
   //return muBlock([muExists(getEnter(p, btscopes), code), falseCont]);
 } 

MuExp translatePatAsListElem(p:(Pattern) `<Literal lit>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    if(lit is regExp){
        startcursor = muTmpInt(nextTmp("<cursor.name>_start"), topFunctionScope());
        return muBlock([ muConInit(startcursor, cursor),
                         translateRegExpLiteral(lit.regExpLiteral, muSubscript(subject, subjectType, startcursor), getEnter(p, btscopes), 
                                                muBlock([ muAssign(cursor, muAddNativeInt(startcursor, muCon(1))), trueCont ]),
                                                falseCont)
                       ]);
    }
 
    return muIfElse(muAndNativeBool(muLessNativeInt(cursor, sublen), muEqual(translate(lit), muSubscript(subject, subjectType, cursor))), 
                    muBlock([ muIncNativeInt(cursor, muCon(1)), 
                              trueCont
                            ]),
                    falseCont);
}

// Multi variables

bool isUsed(MuExp _var, MuExp _exp){
    return true; // TODO
    //nm = var.name;
    //return /nm := exp; // In some cases, the type in the var can still be a type var, so only look for the var name;
}

MuExp translatePatAsListElem(p:(Pattern) `<QualifiedName name>*`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    return translateMultiVarAsListElem(mkVar(p), isDefinition(name.src), lookahead, subjectType, subject, sublen, cursor, posInPat, getEnter(p, btscopes), trueCont, falseCont, restore=restore);
}

MuExp translatePatAsListElem(p:(Pattern) `*<Name name>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    return translateMultiVarAsListElem(mkVar(p), isDefinition(name.src), lookahead, subjectType, subject, sublen, cursor, posInPat, getEnter(p, btscopes), trueCont, falseCont, restore=restore);
} 

MuExp translatePatAsListElem(p:(Pattern) `*<Type tp> <Name name>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    return translateMultiVarAsListElem(mkVar(p), isDefinition(name.src), lookahead, subjectType, subject, sublen, cursor, posInPat, getEnter(p, btscopes), trueCont, falseCont, restore=restore);
}

MuExp translatePatAsListElem(p:(Pattern) `+<Pattern argument>`, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    throw "splicePlus pattern";
}

// TODO: optimize last multivar in list pattern

MuExp translateMultiVarAsListElem(MuExp var, bool isDefinition, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int _posInPat, str enter, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    fuid =  topFunctionScope();
    v = nextTmp("<unescapeAndStandardize(var.name)>_<abs(var.pos)>");
    startcursor = muTmpInt(v + "_start", fuid);
    savedcursor = muTmpInt(cursor.name + "_saved", fuid);
    len = muTmpInt(v + "_len", fuid);
    prevlen = muTmpInt(v + "_prevlen", fuid);
    //var.atype = alist(avalue()); // = muVar(prettyPrintName("<name>"), fuid, pos, alist(avalue()));
    varPresent =!isWildCard(var.name);
    needsCheck = !asubtype(subjectType, var.atype);
    
    code = muBlock([]);
    if(lookahead.nMultiVar == 0 && !(varPresent && isUsed(var, trueCont) || needsCheck)){
        code = muBlock([ muConInit(startcursor, cursor), 
                         muConInit(len, muSubNativeInt(muSubNativeInt(sublen, startcursor), muCon(lookahead.nElem))),         
                         muAssign(cursor, muAddNativeInt(startcursor, len)),
                         muExists(enter, trueCont),
                         falseCont
                       ]);
                       
    } else {
        if(isDefinition || !varPresent){
           if(needsCheck && !varPresent){
                var.name = var.name + nextTmp();
           }
           asgCursor = muBlock([ muAssign(cursor, muAddNativeInt(startcursor, len)), trueCont ]);
           if(needsCheck){
                asgCursor =  muIf(muValueIsSubtypeOf(var, var.atype), asgCursor);
           }
           code = muBlock([ muConInit(startcursor, cursor),
                            
                            muForRangeInt(enter, len, 0, 1, muSubNativeInt(muSubNativeInt(sublen, startcursor), muCon(lookahead.nElem)), // changed
                                          muBlock([ restore,
                                                    *( (varPresent && isUsed(var, trueCont) || (needsCheck && !varPresent)) ? [muConInit(var, muSubList(subject, startcursor, len))] : [] ),
                                                    asgCursor
                                                  ]),
                                          falseCont)
                          ]);
        } else {
           code = muBlock([ muConInit(startcursor, cursor),
                            muConInit(len, muSubNativeInt(muSubNativeInt(sublen, startcursor), muCon(lookahead.nElem))),   
                            muConInit(prevlen, muSize(var, alist(avalue()))),
                            muExists(enter,
                                muIf(muGreaterEqNativeInt(len, prevlen), 
                                     muIfElse(muIsInitialized(var),
                                              muIf(muEqual(var, muSubList(subject, startcursor, prevlen)),
                                                   muBlock([ muAssign(cursor, muAddNativeInt(startcursor, prevlen)),
                                                             trueCont
                                                           ])),
                                              muBlock([ muAssign(var, muSubList(subject, startcursor, prevlen)),
                                                        muAssign(cursor, muAddNativeInt(startcursor, prevlen)),
                                                        trueCont
                                                      ])))),
                            falseCont   // There are no other values to try when a following element fails
                          ]);
        }
   }
    if(needsCheck){
        code = muIfElse(muValueIsComparable(subject, var.atype), code, falseCont);
    }
    return code;
}

default MuExp translatePatAsListElem(Pattern p, Lookahead lookahead, AType subjectType, MuExp subject, MuExp sublen, MuExp cursor, int posInPat, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore=muBlock([])) {
    try {
        pcon = muCon(translatePatternAsConstant(p));
        return muIfElse(muAndNativeBool(muLessNativeInt(cursor, sublen), muEqual(muSubscript(subject, subjectType, cursor), pcon)),         
                        muBlock([ muAssign(cursor, muAddNativeInt(cursor, muCon(1))),
                                  trueCont ])
                        , falseCont // <<<<
                        );                            
    } catch: {
        if(!isEmpty(getResume(p, btscopes))){
            // Elements that follow p have moved the cursor when the next solution of p is tried
            startcursor = muTmpInt(nextTmp("<cursor.name>_start"), topFunctionScope());
            return muBlock([ muConInit(startcursor, cursor),
                             translatePat(p, getListElementType(subjectType), muSubscript(subject, subjectType, startcursor), btscopes, 
                                          muValueBlock(avalue(), [ muAssign(cursor, muAddNativeInt(startcursor, muCon(1))), trueCont ]), 
                                          falseCont, restore=restore)
                           ]);
        }
        return translatePat(p, getListElementType(subjectType), muSubscript(subject, subjectType, cursor), btscopes, 
                               muValueBlock(avalue(), [ muIncNativeInt(cursor, muCon(1)), trueCont]), 
                               falseCont, restore=restore
                           );
   }
}

// -- variable becomes pattern ---------------------------------------

BTSCOPES addBTScopes(p:(Pattern) `<Name _> : <Pattern pattern>`, str enter, BTSCOPES btscopes)
    = copyBTScope(p, pattern, addBTScopes(pattern, enter, btscopes));

MuExp translatePat(p:(Pattern) `<Name name> : <Pattern pattern>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
    if(subjectAssigned){
         return translatePat(pattern, subjectType, subjectExp, btscopes, trueCont, falseCont, subjectAssigned=false, restore=restore);
    } else {
        var = mkVar(prettyPrintName(name), name.src);
        asg = isDefinition(name.src) ? muVarInit(var, subjectExp) : muAssign(var, subjectExp);
        return translatePat(pattern, subjectType, subjectExp, btscopes, muValueBlock(avalue(), [ asg, trueCont ]), falseCont, subjectAssigned=subjectAssigned, restore=restore);
    }
}

// -- as type pattern ------------------------------------------------

BTSCOPES addBTScopes(p:(Pattern) `[ <Type _> ] <Pattern argument>`, str enter, BTSCOPES btscopes)
    = copyBTScope(p, argument, addBTScopes(argument, enter, btscopes));

MuExp translatePat(p:(Pattern) `[ <Type tp> ] <Pattern argument>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) =
    muIfElse(muValueIsSubtypeOf(subjectExp, translateType(tp)), 
             translatePat(argument, subjectType, subjectExp, btscopes, trueCont, falseCont, subjectAssigned=subjectAssigned, restore=restore),
             falseCont);

// -- descendant pattern ---------------------------------------------

BTSCOPES addBTScopes(p:(Pattern) `/ <Pattern pattern>`, str enter, BTSCOPES btscopes) {
    enterDesc = "<enter>_DESC<getLoc(p).offset>";
    if((Pattern) `! <Pattern antiPattern>` := pattern){
        // `/!P` is translated as `!(/P)` (see translatePat) and has at most one solution
        return setBTScope(p, enterDesc, "", addBTScopes(antiPattern, enterDesc, btscopes));
    }
    btscopes = addBTScopes(pattern, enterDesc, btscopes);
    // When pattern has no more solutions, try the next descendant
    return setBTScope(p, enterDesc, getResume([pattern], btscopes, noResume=enterDesc), btscopes);
}

MuExp translatePat(p:(Pattern) `/ <Pattern pattern>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont,  bool subjectAssigned=false, MuExp restore=muBlock([])){
    if((Pattern) `! <Pattern antiPattern>` := pattern){
        // `/!P` matches when no descendant matches P, i.e., it is equivalent to `!(/P)`.
        // An anti pattern binds no variables, hence there is at most one solution.
        anyMatch = nextLabel("DESC_ANTI");
        return muIfExp(muExists(anyMatch, translateDescendant(p, antiPattern, subjectType, subjectExp, btscopes, muSucceed(anyMatch), muFail(anyMatch), restore)),
                       falseCont,
                       trueCont);
    }
    return translateDescendant(p, pattern, subjectType, subjectExp, btscopes, trueCont, falseCont, restore);
}

// Succeed (trueCont) for every descendant of subjectExp that matches pattern; falseCont when there are no (more) descendants
MuExp translateDescendant(Pattern p, Pattern pattern, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, MuExp restore){
	enterDesc = getEnter(p, btscopes);
	concreteMatch = concreteTraversalAllowed(pattern, subjectType);

	reachable_syms = { avalue() };
	reachable_prods = {};
	
    if(optimizeVisit()){
	   tc = getTypesAndConstructorNames(pattern);
       <reachable_syms, reachable_prods>  = getReachableTypes(subjectType, tc.constructors, tc.types, concreteMatch);
    }
    descriptor = descendantDescriptor(concreteMatch, reachable_syms, reachable_prods, getReifiedDefinitions());
    fuid = topFunctionScope();
    elmType = ( avoid() | alub(it, sym) | sym <- reachable_syms );
    elem = muTmpIValue(nextTmp("elem"), fuid, elmType);
  
    patType = getType(pattern);
 
    myFail = muFail(enterDesc);  // try the next descendant

    body = translatePat(pattern, avalue(), elem, btscopes, trueCont, myFail, restore=restore);

    if(!isVoidAType(patType)){
        body = muIfElse(muValueIsComparable(elem, patType), body, myFail);
    }

    return muForAll(enterDesc, elem, aset(elmType), muDescendantMatchIterator(subjectExp, descriptor), body, falseCont);
}

// Is  a pattern a concretePattern?
// Note that a callOrTree pattern always requires a visit of the production to inspect labeled fields and is etherefore
// NOT a concrete pattern

bool isConcretePattern(Pattern p) {
    tp = getType(p);
    return isSyntaxType(tp) && !(p is callOrTree); // && Symbol::sort(_) := tp;
}  
	
bool isConcreteType(AType subjectType) =
	(  isSyntaxType(subjectType)
	|| asubtype(subjectType, treeType) && subjectType != treeType
	);
	
bool concreteTraversalAllowed(Pattern pattern, AType subjectType) =
    isConcreteType(subjectType) && isConcretePattern(pattern);

// -- anti pattern ---------------------------------------------------
    
// The anti pattern `!P` matches when P does not match. It binds no variables and has at most one solution,
// so it behaves as a backtrack-free pattern in its enclosing scope. P gets its own scope (see antiLabel),
// so that all its (internal) backtracking ends inside that scope.

str antiLabel(Pattern p, str enter) = "<enter>_ANTI<getLoc(p).offset>";

BTSCOPES addBTScopes(p:(Pattern) `! <Pattern pattern>`, str enter, BTSCOPES btscopes)
    = setBTScope(p, enter, "", addBTScopes(pattern, antiLabel(p, enter), btscopes));

MuExp translatePat(p:(Pattern) `! <Pattern pattern>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])){
    enterAnti = antiLabel(p, getEnter(p, btscopes));
    matchesPattern = muExists(enterAnti, translatePat(pattern, subjectType, subjectExp, btscopes, muSucceed(enterAnti), muFail(enterAnti), subjectAssigned=subjectAssigned, restore=restore));
    return muIfExp(matchesPattern, falseCont, trueCont);
}
// -- typed variable becomes pattern ---------------------------------

BTSCOPES addBTScopes(p:(Pattern) `<Type _> <Name _> : <Pattern pattern>`, str enter, BTSCOPES btscopes)
    = copyBTScope(p, pattern, addBTScopes(pattern, enter, btscopes));

MuExp translatePat(p:(Pattern) `<Type tp> <Name name> : <Pattern pattern>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
    trType = translateType(tp);
  
    if(isWildCard("<name>")){
         trPat = translatePat(pattern, subjectType, subjectExp, btscopes, trueCont, falseCont, subjectAssigned=subjectAssigned, restore=restore);
         // TODO JURGEN: this static subtype test is not correct, the static subjecttype may be \value, but still this code should check
         // whether or not the value is accidentally the right trType!
         return asubtype(subjectType, trType) ? trPat : muIfElse(muValueIsSubtypeOf(subjectExp, trType), trPat, falseCont);
    }
    loc fuid = |global-scope:///|; int pos=0;           // TODO: this keeps type checker happy, why?
    <fuid, pos> = getVariableScope(prettyPrintName(name), name.src);
    ppname = prettyPrintName(name);
    var = muVar(ppname, fuid, pos, trType/*[alabel=ppname]*/, patternVariableId());
    trueCont2 = trueCont;
    if(!(subjectExp has name) || subjectExp has name && subjectExp.name != var.name){
        trueCont2 =  muValueBlock(avalue(), [ /*subjectAssigned ? muAssign(var, subjectExp) :*/ muVarInit(var, subjectExp), trueCont ]);
    } 
    trPat = translatePat(pattern, subjectType, subjectExp, btscopes, trueCont2, falseCont, subjectAssigned=subjectAssigned, restore=restore);
    return asubtype(subjectType, trType) ? trPat :  muIfElse(muValueIsSubtypeOf(subjectExp, trType), trPat, falseCont);
}

MuExp translatePat(p:(Pattern) `<Concrete con>`, AType subjectType, MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) {
  return translateConcretePattern(con, getType(con), subjectExp, btscopes, trueCont, falseCont, restore=restore);
} 

// -- default rule for pattern ---------------------------------------

default MuExp translatePat(Pattern p, AType subjectType,  MuExp subjectExp, BTSCOPES btscopes, MuExp trueCont, MuExp falseCont, bool subjectAssigned=false, MuExp restore=muBlock([])) { 
    //iprintln(p);
    return muValueBlock(avalue(), [muThrow(muCon("could not translate pattern <p>: <p.src>"), p.src)]); 
}


/*****************************************************************************/
/*                      Constant Patterns                                    */
/* - try to translate a pattern to a constant (and throw an exception when   */
/*   this is impossible                                                      */
/*****************************************************************************/

value getLiteralValue((Literal) `<Literal s>`) =  readTextValueString("<s>") when isConstant(s);

bool isConstant(StringLiteral l) = l is nonInterpolated;
bool isConstant(LocationLiteral l) = l.protocolPart is nonInterpolated && l.pathPart is nonInterpolated;
bool isConstant(RegExpLiteral _)  = false;
default bool isConstant(Literal _) = true;
 
value translatePatternAsConstant(p:(Pattern) `<Literal lit>`) = getLiteralValue(lit) when isConstant(lit);

value translatePatternAsConstant(p:(Pattern) `<Pattern expression> ( <{Pattern ","}* arguments> <KeywordArguments[Pattern] keywordArguments> )`) {
  if(!isEmpty("<keywordArguments>")) throw "Not a constant pattern: <p>";
  if(isADTAType(getType(p))) throw "ADT pattern not considered constant: <p>";
  node_name = expression is literal && expression.literal is string ? "<expression>"[1..-1] : "<expression>";
  return makeNode(node_name, [ translatePatternAsConstant(pat) | Pattern pat <- arguments ]);
}
    
value translatePatternAsConstant(p:(Pattern) `{<{Pattern ","}* pats>}`) {
    res = { translatePatternAsConstant(pat) | Pattern pat <- pats };
    return res;
}

value translatePatternAsConstant(p:(Pattern) `[<{Pattern ","}* pats>]`) = [ translatePatternAsConstant(pat) | Pattern pat <- pats ];

value translatePatternAsConstant(p:(Pattern) `\<<{Pattern ","}* pats>\>`) {
  lpats = [ pat | pat <- pats]; // TODO
  return ( <translatePatternAsConstant(lpats[0])> | it + <translatePatternAsConstant(lpats[i])> | i <- [1 .. size(lpats)] );
}

//value translatePatternAsConstant(list[Pattern] pats)
//    = [ translatePatternAsConstant(pat) | Pattern pat <- pats ];

default value translatePatternAsConstant(Pattern p){
  throw "Not a constant pattern: <p>";
}

value translateConcretePatternAsConstant(p:appl(Production::prod(sort(str A),[Symbol::lit(str litA)],{}),[appl(prod(Symbol::lit(litA),[\char-class([CharRange::range(int charA,charA)])], {}),[Tree::char(charA)])])) {
    return p;
}
value translateConcretePatternAsConstant(p:Production::prod(Symbol::lit(str charA),[\char-class([CharRange::range(int charR,charR)])],{})) {
    return p;
}
value translateConcretePatternAsConstant(p:appl(Production::prod(Symbol::sort(str A), [Symbol::lit(str Alit)], {}),[appl(prod(lit(Alit), [\char-class([CharRange::range(int charA, charA)])], {}), [Tree::char(charA)])])) {
    return p; 
}

value translateConcretePatternAsConstant(p:appl(Production::regular(Symbol::\iter-seps(sort(str A),[Symbol::layouts(str Alayout)])), [arg])){
    translateConcretePatternAsConstant(arg);
    return p;
}

default value translateConcretePatternAsConstant(Pattern p){
    throw "Not a constant pattern: <p>";
}