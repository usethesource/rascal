module lang::rascal::\syntax::tests::ConcreteSyntax

import Node;

syntax A 
  = a:"a" 
  | b:"b"
  | left two: A lhs A rhs 
  ;

syntax S 
  = "s"
  | "epsilon" () "."
  | "opt" S? "."
  | "seq2" (S S) "."
  | "seq3" (S S S) "."
  | "alt2" (S | T) "."
  | "star" S* list "."
  | "plus" S+ plist "."
  | "starsep" {S T}* slist "."
  | "plussep" {S T}+ pslist "."
  ;
  
syntax T 
  = "t";

lexical X
  = "x"
  | "list" X* xs "."
  ;
     
layout WS = [\t\n\ ]* !>> [\t\n\ ];
   
public A given_a = (A) `a`;  
public A given_b = (A) `b`;  
public A given_aa = (A) `a a`; 
public A given_ab = (A) `a b`;      

public A twoA = (A) `<A given_a> <A given_a>`;
public A threeA = (A) `<A given_aa> <A given_a>`; 

public test bool typeMatch() = A _ := given_a;
public test bool twoMatch() = (A) `<A a1> <A a2>` := twoA && a1 == given_a && a2 == given_a;
public test bool twoMatch2() = (A) `<A a1> <A a2>` := given_ab && a1 := given_a && a2 := given_b;
public test bool threeMatch() = (A) `<A a1> <A a2> <A a3>` := threeA && a1 := given_a && a2 := given_a && a3 := given_a;
 
// testing regular expressions

public S s = (S) `s`;
public T t = (T) `t`;
public S eps = (S) `epsilon.`;
public S opt1 = (S) `opt.`;
public S opt2 = (S) `opt <S s>.`;
public S seq2 = (S) `seq2 <S s> <S s>.`;
public S seq3 = (S) `seq3 <S s> <S s> <S s>.`;
public S alt2_1 = (S) `alt2 <S s>.`;
public S alt2_2 = (S) `alt2 <T t>.`;
public S star_none = (S) `star.`;
public S star_one = (S) `star <S s>.`;
public S star_two = (S) `star <S s> <S s>.`;
public S plus_one = (S) `plus <S s>.`;
public S plus_two = (S) `plus <S s> <S s> <S s>.`;

public S star_sep_none = (S) `starsep.`;
public S star_sep__one = (S) `starsep <S s>.`;
public S star_sep__two = (S) `starsep <S s> <T t> <S s>.`;
public S plus_sep__one = (S) `plussep <S s>.`;
public S plus_sep__two = (S) `plussep <S s> <T t> <S s> <T t> <S s>.`;

public test bool matcheps() = (S) `epsilon .` := eps; 

public test bool matchopt1() = (S) `opt .` := opt1;
public test bool matchopt2() = (S) `opt s.` := opt2;
//public test bool matchopt2() = (S) `opt <S? _>.` := opt1;
//public test bool matchopt2() = (S) `opt <S? _>.` := opt2;

public test bool matchseq1() = (S) `seq2 s s.` := seq2;
public test bool matchseq2() = (S) `seq2 s <S _>.` := seq2;
//public test bool matchseq3() = (S) `seq2 <(S S) _>.` := seq2;

public test bool matchstar() = (S) `star .` := star_none;
public test bool matchstar2() = (S) `star s.` := star_one;
public test bool matchstar3() = (S) `star <S s1>.` := star_one && s1 == s; 
public test bool matchstar4() = (S) `star <S* _>.` := star_two;
public test bool matchstar5() = (S) `star <S _> <S* _>.` := star_two;

public test bool splicestar1() = (S*) x := star_two.\list && (S) `star s s s s.` := (S) `star <S x> <S* x>.` ;

// a list variable is spliced, also when its hole is declared with the type of a single element
public test bool splicestar2() = (S*) x := star_two.\list && (S) `star s s.` := (S) `star <S x>.`;
public test bool splicestar3() = (S*) x := star_two.\list && (S) `star s s s.` := (S) `star s <S x>.`;
public test bool splicestar4() = (S*) x := star_none.\list && (S) `star .` := (S) `star <S x> <S x>.`;
public test bool spliceplus1() = (S+) x := plus_one.plist && (S) `plus s s.` := (S) `plus <S x> <S x>.`;
public test bool splicestarsep1() = ({S T}*) x := star_sep__two.slist && (S) `starsep s t s t s t s.` := (S) `starsep <S x> t <S x>.`;

// no separators are left behind when an empty list is spliced
public test bool spliceempty1() = (S*) x := star_none.\list && (S) `star s.` := (S) `star <S* x> s.`;
public test bool spliceempty2() = (S*) x := star_none.\list && (S) `star s.` := (S) `star s <S* x>.`;
public test bool spliceempty3() = (S*) x := star_none.\list && (S) `star s.` := (S) `star <S* x> <S* x> s.`;
public test bool spliceempty4() = (S*) x := star_none.\list && (S) `star s.` := (S) `star s <S* x> <S* x>.`;
public test bool spliceempty5() = (S*) x := star_none.\list && (S) `star .` := (S) `star <S* x> <S* x> <S* x>.`;
public test bool spliceemptysep1() = ({S T}*) x := star_sep_none.slist && (S) `starsep s.` := (S) `starsep <{S T}* x> t s.`;
public test bool spliceemptysep2() = ({S T}*) x := star_sep_none.slist && (S) `starsep s.` := (S) `starsep s t <{S T}* x>.`;

@ignoreInterpreter{drops the separator when an empty list is spliced between two other elements}
public test bool spliceempty6() = (S*) x := star_none.\list && (S) `star s s.` := (S) `star s <S* x> s.`;
@ignoreInterpreter{drops the separator when an empty list is spliced between two other elements}
public test bool spliceempty7() = (S*) x := star_none.\list && (S*) y := star_two.\list && (S) `star s s s s.` := (S) `star <S* y> <S* x> <S* y>.`;
@ignoreInterpreter{drops the separators when an empty list is spliced between two other elements}
public test bool spliceemptysep3() = ({S T}*) x := star_sep_none.slist && (S) `starsep s t s.` := (S) `starsep s t <{S T}* x> t s.`;
@ignoreInterpreter{drops the separators when an empty list is spliced between two other elements}
public test bool spliceemptysep4() = ({S T}*) x := star_sep_none.slist && ({S T}*) y := star_sep__two.slist 
                                     && (S) `starsep s t s t s t s.` := (S) `starsep <{S T}* x> t <{S T}* y> t <{S T}* x> t <{S T}* y>.`;

@ignoreInterpreter{the pattern `(X*) x` gives a static error for a list of lexicals: Expected X*, but got X*}
public test bool splicelexical1() = (X*) x := ((X) `listxx.`).xs && (X) `listxxxx.` := (X) `list<X x><X x>.`;

test bool noLocAnnos() {
  a = (A) `a b`;
  kwParams = {kw | /node t := a, kw <- getKeywordParameters(t)};
  return "loc" notin kwParams;
}
