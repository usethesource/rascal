/*
 * Copyright (c) 2018-2025, NWO-I CWI, Swat.engineering and Paul Klint
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *
 * 1. Redistributions of source code must retain the above copyright notice,
 * this list of conditions and the following disclaimer.
 *
 * 2. Redistributions in binary form must reproduce the above copyright notice,
 * this list of conditions and the following disclaimer in the documentation
 * and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
 * LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
 * CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
 * SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
 * INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
 * CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
 * ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 */
package org.rascalmpl.runtime.traverse;

import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;

import org.rascalmpl.values.parsetrees.ITree;
import org.rascalmpl.values.parsetrees.ProductionAdapter;

import io.usethesource.vallang.IBool;
import io.usethesource.vallang.IConstructor;
import io.usethesource.vallang.INode;
import io.usethesource.vallang.IValue;
import io.usethesource.vallang.type.Type;

/**
 * Create a descendant descriptor given
 * 1: symbolset, array of symbols to be visited
 * 2: prodset, array of productions to be visited
 * 3: concreteMatch, indicates a concrete or abstract match
 */

public class DescendantDescriptor implements IDescendantDescriptor {
	private final HashSet<Object> mSymbolSet;
	private final Map<Type, Boolean> mContainers = new HashMap<>(); // results of mayHaveMatchingElements
	private final boolean concreteMatch;
	final boolean debug = false;
	
	public DescendantDescriptor(Type[] symbolset, IConstructor[] prodset, IBool concreteMatch){
		mSymbolSet = new HashSet<Object>(symbolset.length + prodset.length);
		this.concreteMatch = concreteMatch.getValue();
		
		for(Type tp : symbolset){
			mSymbolSet.add(tp);								// Add as TYPE to the set
		}
		
		for(IConstructor cons: prodset){
			mSymbolSet.add(cons);							// Add the production itself to the set
		}
	}
	
	@Override
	public boolean isConcreteMatch(){
		return concreteMatch;
	}
	
	@Override
	public boolean isAllwaysTrue(){
		return false;
	}
	
	@Override
	public IBool shouldDescentInAbstractValue(final IValue subject) {
		//assert !concreteMatch : "shouldDescentInAbstractValue: abstract traversal required";
	
		IBool res = subject instanceof INode || mayHaveMatchingElements(subject.getType()) ? TRUE : FALSE;
		if(debug) System.err.println("shouldDescentInAbstractValue(" + res + "): " + subject);
		return res;
	}
	
	/**
	 * Can a value of this type contain values that are of interest? This looks at the elements instead of searching
	 * for the type itself, since the type of a value can be more specific than the declared type that is known to the compiler,
	 * e.g., the value [1,2] of a field of type list[num] has type list[int].
	 */
	private boolean mayHaveMatchingElements(Type type) {
		Boolean known = mContainers.get(type);
		if (known == null) {
			known = false;
			if (type.isList() || type.isSet()) {
				known = isOfInterest(type.getElementType());
			} else if (type.isMap()) {
				known = isOfInterest(type.getKeyType()) || isOfInterest(type.getValueType());
			} else if (type.isTuple()) {
				for (int i = 0; i < type.getArity() && !known; i++) {
					known = isOfInterest(type.getFieldType(i));
				}
			}
			mContainers.put(type, known);
		}
		return known;
	}
	
	private boolean isOfInterest(Type type) {
		if (type.isSubtypeOf(TF.nodeType()) || type.intersects(TF.nodeType())) {
			return true; // may be a node, constructor or parse tree: all their children are inspected
		}
		for (Object symbol : mSymbolSet) {
			if (symbol instanceof Type && type.intersects((Type) symbol)) {
				return true;
			}
		}
		return mayHaveMatchingElements(type);
	}
	
	@Override
	public IBool shouldDescentInConcreteValue(final ITree subject) {
		//assert concreteMatch : "shouldDescentInConcreteValue: concrete traversal required";
		if (subject.isAppl()) {
			IConstructor prod = (IConstructor) subject.getProduction();
			if (ProductionAdapter.isError(prod)) {
				prod = ProductionAdapter.getErrorProduction(prod); // an error tree has (some of) the children of the original production
			}
			IBool res =  mSymbolSet.contains(prod) ? TRUE : FALSE;
			if(debug) System.err.println("shouldDescentInConcreteValue(" + res + "): " + subject);
			return res;
		}
		if (subject.isAmb()) {
			if(debug) System.err.println("shouldDescentInConcreteValue(" + true + "): " + subject);
			return TRUE;
		}
		if(debug) System.err.println("shouldDescentInConcreteValue(" + false + "): " + subject);
		return FALSE;
	}
}
