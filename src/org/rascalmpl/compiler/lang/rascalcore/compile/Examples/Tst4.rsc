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
module lang::rascalcore::compile::Examples::Tst4
import Content;
 
str f(str s, bool b = false) = "xxx";
 
void xxx(bool b = false){
 	Response reply(get(/^\/cytoscape$/)) {
        return response("abc", f);
    }
}

// public map[str,num] benchmark(map[str, void()] Cases) {
// 	return ();
// }

// private void benchmark(int n) {
// }
       

// data Calculator;
// Calculator id(Calculator calc) = calc;
// void f(){
//     value currentAction = 0;

//     void checkDep(loc l){
//             if(Calculator calc := currentAction){
//                 id(calc);
//             }
//     }
// }

// data D = d(int n, str s) | e(int n, str s);
         
// int f(D x){
//   if(d(n, _) := x){
//     return n;
//     }  else if(e(n, _) := x){
//       return n;
//     }
//      return -1;  
// }

// import analysis::typepal::ISolver;
// import lang::rascalcore::check::AType;

// extend lang::rascalcore::check::ATypeInstantiation;

//        void xxx (QualifiedName n, Solver s){
//             baseType = s.getType(n);
//             if(aadt(adtName, params1, _) := baseType){
//                 ;
//             } else if(aalias(aname, params2, aliased) := baseType){
//                 ;
//             }
//         }

// void toString(list[int] x) {
//   for(int k <- x, !(3 := k)){
// ;
//   }
// }  