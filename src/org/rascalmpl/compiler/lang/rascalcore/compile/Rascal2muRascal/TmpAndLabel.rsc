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
module lang::rascalcore::compile::Rascal2muRascal::TmpAndLabel

//import IO;
import List;
import ListRelation;
import String;
import lang::rascalcore::check::AType;
import lang::rascalcore::check::ATypeUtils;
import lang::rascalcore::check::NameUtils;
import lang::rascal::\syntax::Rascal;
import lang::rascalcore::compile::muRascal::AST;

/*
 * Management of temporaries and labels.
 */

public void resetTmpAndLabel(){
    currentModule = |unknown:///|;
	tmpVar = -1;
	tmpLabel = -1;
	loops = [];
	itVariables = [];
	writerVariables = [];
	//tryCatchFinally = [];
	visits = [];
	functionScopes = [];
	functionDeclarations = [];
	state_usingTypeParams = [];
	failScopes = [[]];
    resetClosureCounter();
}

private loc currentModuleScope = |unknown:///|;

void setModuleScope(loc l){
    currentModuleScope = l;
}

loc getModuleScope()
    = currentModuleScope;

// Generation of temporary variables and labels

private int tmpVar = -1;   						// *** state

str nextTmp(){
	tmpVar += 1;
    return "$TMP<tmpVar>";
}

str nextTmp(str name){
    tmpVar += 1;
    return "$<name><tmpVar>";
}

private int tmpLabel = -1;						// *** state

str nextLabel(){
	tmpLabel += 1;
	return "LAB<tmpLabel>";
}

str nextLabel(str prefix){
	tmpLabel += 1;
	return "<prefix><tmpLabel>";
}

// Keep track of loop nesting. This is used for
// - append
// - break/continue/fail

// - label: the label of the loop
// - next:  the label to continue at to get the next iteration of the loop

private lrel[str label, str next, loc fuid] loops = []; // *** state

void enterLoop(str name, loc fuid, str next = name){
  loops = <name,next,fuid> + loops;
}

// Target of `continue;`
str getContinueTarget() = top(loops).next;

// Target of `continue name;`
str getContinueTarget(str name){
    for(<name, str next, _> <- loops) return next;
    return name;
}

str currentLoop(){
  return top(loops).label;
}

str currentLoop(DataTarget target){
  if(target is empty)
     return currentLoop();
  else
     return "<target.label>";
}

loc getCurrentLoopScope() {
  return top(loops).fuid;
}

loc getCurrentLoopScope(DataTarget target) {
  if(target is empty) {
      return getCurrentLoopScope();
  } else {
      return topFunctionScope();
  }
}

void leaveLoop(){
  loops = tail(loops);
}

// Fail scopes: the constructs that are a target for a `fail` statement (if, while, for, case, function).
// - name:   the label (or function name) used in `fail name;`
// - target: the muRascal label to fail to, in order to get the next match of that construct
// A fail statement cannot leave a function, therefore each function (or closure) has its own list of fail scopes.

alias FailScopes = lrel[str name, str target];

private list[FailScopes] failScopes = [[]];               // *** state

void enterFailScope(str name, str target){
    failScopes[0] = <name, target> + failScopes[0];
}

void enterFailScope(Label label, str alt, str target){
    enterFailScope(label is \default ? prettyPrintName(label.name) : alt, target);
}

void leaveFailScope(){
    failScopes[0] = tail(failScopes[0]);
}

// Target of `fail;`, or "" when there is none
str getFailTarget() = isEmpty(failScopes[0]) ? "" : failScopes[0][0].target;

// Target of `fail name;`, or "" when there is none
str getFailTarget(str name){
    targets = failScopes[0][name];
    return isEmpty(targets) ? "" : targets[0];
}

str getLabel(Label label) =
  (label is \default) ? "<label.name>" : nextTmp();

str getLabel(Label label, str alt) =
  (label is \default) ? "<label.name>" : nextLabel(alt);

// Keep track of possibly nested "it" variables in reducers

private list[MuExp] itVariables = []; // *** state

void pushIt(MuExp var){
  itVariables = var + itVariables;
}

void popIt(){
  itVariables = tail(itVariables);
}

MuExp topIt() = top(itVariables);

// Administration for possibly nested list/set writers related to splicing list/set elements

private list[str] writerVariables = [];			// *** state

void enterWriter(str name){
  writerVariables = name + writerVariables;
}

void leaveWriter(){
  writerVariables = tail(writerVariables);
}

private list[loc] functionDeclarations = []; // *** state
private bool state_inSignatureSection = false;
private list[bool] state_usingTypeParams = []; // for each of functionDeclarations: does it use type parameters?

void enterFunctionDeclaration(loc src, bool useTypeParams){
    functionDeclarations = src + functionDeclarations;
    failScopes = [[], *failScopes];
    state_inSignatureSection = false;
    state_usingTypeParams = useTypeParams + state_usingTypeParams;
}

// Does the current function use type parameters? False outside functions, e.g., in the initialization of a module variable
bool usingTypeParams() = !isEmpty(state_usingTypeParams) && top(state_usingTypeParams);

bool inSignatureSection() = state_inSignatureSection;

void enterSignatureSection(){
    state_inSignatureSection = true;
}
void leaveSignatureSection() {
    state_inSignatureSection = false;
}

void leaveFunctionDeclaration(){
    if(!isEmpty(functionDeclarations)){
        functionDeclarations = tail(functionDeclarations);
        state_usingTypeParams = tail(state_usingTypeParams);
        failScopes = tail(failScopes);
    }
    state_inSignatureSection = false;
}

loc currentFunctionDeclaration(){
    return top(functionDeclarations);
}

// Administration of function scopes;
// needed to translate 'visit' expressions and generate function declarations for 'visit' cases

private lrel[loc scope,int counter] functionScopes = []; // *** state

loc topFunctionScope() = isEmpty(functionScopes) ? |global-scope:///| : top(functionScopes)[0] /*.scope*/;

int nextVisit() {
	int counter = top(functionScopes).counter;
	functionScopes = <top(functionScopes)[0]/*.scope*/, counter + 1> + tail(functionScopes);
	return counter;
}

void enterFunctionScope(loc fuid) {
	functionScopes = <fuid,0> + functionScopes;
}

void leaveFunctionScope() {
	functionScopes = tail(functionScopes);
}

private list[AType] visits = [];		// *** state

//AType topCaseType() = top(visits);

void enterVisit(AType subjectType) {
	visits = subjectType + visits;
}

bool inStringVisit(){
    return !isEmpty(visits) && isStrAType(top(visits));
}

void leaveVisit() {
	visits = tail(visits);
}

void fillCaseType(AType t) {
	visits = t + tail(visits);
}

//void clearCaseType() {
//	visits = avoid() + tail(visits);
//}

// TODO: duplicates in CheckerCommon
private int closureCounter = 0;

private int getNextClosure(){
    int counter = closureCounter;
    closureCounter += 1;
    return counter;
}

void resetClosureCounter(){
    closureCounter = 0;
}

str generateClosureName() = "$CLOSURE_<getNextClosure()>";
