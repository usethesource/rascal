/*
 * Copyright (c) 2018-2026, NWO-I CWI and Swat.engineering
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
package org.rascalmpl.values;

import java.util.Iterator;
import java.util.Map;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;

import io.usethesource.vallang.IConstructor;
import io.usethesource.vallang.INode;
import io.usethesource.vallang.IValue;
import io.usethesource.vallang.IValueFactory;
import io.usethesource.vallang.IWithKeywordParameters;
import io.usethesource.vallang.exceptions.FactTypeUseException;
import io.usethesource.vallang.impl.fields.AbstractValueFactoryAdapter;
import io.usethesource.vallang.type.Type;

public class ATypesCache {

	private static Cache<IConstructor, CachedConstructor> cache = Caffeine.newBuilder().build();

    private static final boolean USE_CACHE = true;

	public static IConstructor get(IConstructor c) {
		if (!USE_CACHE || !c.getType().getAbstractDataType().getName().equals("AType")) {
            return c;
        } else {
            return cache.get(c, CachedConstructor::new);
        }
	}

	public static IValueFactory withATypesCache(IValueFactory factory) {
		return new ValueFactory(factory);
	}

	private static class CachedConstructor implements IConstructor {

        private final IConstructor c;

        private CachedConstructor(IConstructor c) {
            this.c = c;
        }

        // -- Object --

        @Override
        public boolean equals(Object obj) {
            return this == obj;
        }

        // -- IConstructor --

        @Override
        public IValue get(int i) {
            return c.get(i);
        }

        @Override
        public int arity() {
            return c.arity();
        }

        @Override
        public String getName() {
            return c.getName();
        }

        @Override
        public Iterable<IValue> getChildren() {
            return c.getChildren();
        }

        @Override
        public Iterator<IValue> iterator() {
            return c.iterator();
        }

        @Override
        public INode setChildren(IValue[] childArray) {
            return c.setChildren(childArray);
        }

        @Override
        public Type getType() {
            return c.getType();
        }

        @Override
        public Type getConstructorType() {
            return c.getConstructorType();
        }

        @Override
        public Type getUninstantiatedConstructorType() {
            return c.getUninstantiatedConstructorType();
        }

        @Override
        public IValue get(String label) {
            return c.get(label);
        }

        @Override
        public IConstructor set(String label, IValue newChild) {
            return c.set(label, newChild);
        }

        @Override
        public boolean has(String label) {
            return c.has(label);
        }

        @Override
        public IConstructor set(int index, IValue newChild) {
            return c.set(index, newChild);
        }

        @Override
        public Type getChildrenTypes() {
            return c.getChildrenTypes();
        }

        @Override
        public IWithKeywordParameters<? extends IConstructor> asWithKeywordParameters() {
            return c.asWithKeywordParameters();
        }
    }

	private static class ValueFactory extends AbstractValueFactoryAdapter {

		public ValueFactory(IValueFactory factory) {
			super(factory);
		}

		@Override
		public IConstructor constructor(Type constructor) {
			return get(super.constructor(constructor));
		}

		@Override
		public IConstructor constructor(Type constructor, IValue... children) {
			return get(super.constructor(constructor, children));
		}

		@Override
		public IConstructor constructor(Type constructor, IValue[] children, Map<String, IValue> kwParams) throws FactTypeUseException {
			return get(super.constructor(constructor, children, kwParams));
		}
	}
}
