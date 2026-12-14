///|
priv struct LocalScopeFrame {
  locals : Map[String, String]
  local_types : Map[String, String]
}

///|
priv struct ResolverState {
  ctx : WorkspaceIndexContext
  file : SourceFileInput
  cur_pkg : String
  imports : Map[String, String]
  occurrences : Array[@scip_model.Occurrence]
  options : IndexOptions
  test_flag : Int32
  scopes : Array[LocalScopeFrame]
  mut next_local_id : Int32
}

///|
fn is_method_stopword(name : String) -> Bool {
  match name {
    "new"
    | "to_string"
    | "to_repr"
    | "equal"
    | "compare"
    | "default"
    | "hash"
    | "length"
    | "is_empty"
    | "get"
    | "set"
    | "push"
    | "pop"
    | "iter"
    | "copy"
    | "clear"
    | "to_json"
    | "from_json" => true
    _ => false
  }
}

///|
fn ResolverState::push_frame(self : ResolverState) -> Unit {
  self.scopes.push({ locals: Map([]), local_types: Map([]), })
}

///|
fn ResolverState::pop_frame(self : ResolverState) -> Unit {
  ignore(self.scopes.pop())
}

///|
fn ResolverState::bind_local(
  self : ResolverState,
  name : String,
  loc : @basic.Location,
  ty_key : String,
) -> Unit {
  if name.is_empty() || name == "_" || self.scopes.is_empty() {
    return
  }
  let sym = "local " + self.next_local_id.to_string()
  self.next_local_id += 1
  let top = self.scopes[self.scopes.length() - 1]
  top.locals[name] = sym
  if !ty_key.is_empty() {
    top.local_types[name] = ty_key
  }
  if self.options.emit_local_symbols {
    self.occurrences.push({
      range: loc_to_scip_range(loc),
      symbol: sym,
      symbol_roles: @scip_model.SymbolRoles(
        @scip_model.ROLE_DEFINITION | self.test_flag,
      ),
      override_documentation: [],
      syntax_kind: 12,
      diagnostics: [],
      enclosing_range: None,
    })
  }
}

///|
fn ResolverState::lookup_local(self : ResolverState, name : String) -> String? {
  for i = self.scopes.length() - 1; i >= 0; i = i - 1 {
    if self.scopes[i].locals.get(name) is Some(sym) {
      return Some(sym)
    }
  }
  None
}

///|
fn ResolverState::lookup_local_type(
  self : ResolverState,
  name : String,
) -> String? {
  for i = self.scopes.length() - 1; i >= 0; i = i - 1 {
    if self.scopes[i].local_types.get(name) is Some(t) {
      return Some(t)
    }
  }
  None
}

///|
fn ResolverState::emit_ref(
  self : ResolverState,
  loc : @basic.Location,
  sym : String,
  is_write~ : Bool = false,
  syntax_kind~ : Int32 = 6,
) -> Unit {
  if sym.is_empty() {
    return
  }
  if @scip_symbol.is_local_fast(sym) && !self.options.emit_local_symbols {
    return
  }
  let access_bit = if is_write {
    @scip_model.ROLE_WRITE_ACCESS
  } else {
    @scip_model.ROLE_READ_ACCESS
  }
  self.occurrences.push({
    range: loc_to_scip_range(loc),
    symbol: sym,
    symbol_roles: @scip_model.SymbolRoles(access_bit | self.test_flag),
    override_documentation: [],
    syntax_kind,
    diagnostics: [],
    enclosing_range: None,
  })
}

///|
fn ResolverState::resolve_pkg_ident_symbol(
  self : ResolverState,
  pkg_alias : String,
  name : String,
  default_suffix : @scip_symbol.DescriptorSuffix,
) -> String {
  let target_pkg = self.imports.get(pkg_alias).unwrap_or(pkg_alias)
  match self.ctx.pkg_exports.get(target_pkg) {
    Some(m) =>
      match m.get(name) {
        Some(sym) => sym
        None =>
          format_pkg_symbol(self.ctx, target_pkg, [
            { name, disambiguator: "", suffix: default_suffix, },
          ])
      }
    None =>
      format_pkg_symbol(self.ctx, target_pkg, [
        { name, disambiguator: "", suffix: default_suffix, },
      ])
  }
}

///|
fn ResolverState::resolve_type(self : ResolverState, ty : @syntax.Type) -> Unit {
  match ty {
    Any(_) => ()
    Option(ty=inner, ..) => self.resolve_type(inner)
    Tuple(tys~, ..) =>
      for t in tys {
        self.resolve_type(t)
      }
    Arrow(args~, res~, ..) => {
      for a in args {
        self.resolve_type(a)
      }
      self.resolve_type(res)
    }
    Name(constr_id~, tys~, ..) => {
      match constr_id.id {
        Dot(pkg~, id~) => {
          let sym = self.resolve_pkg_ident_symbol(pkg, id, Type)
          self.emit_ref(constr_id.loc, sym, syntax_kind=19)
        }
        Ident(name~) =>
          match self.ctx.pkg_exports.get(self.cur_pkg) {
            Some(m) =>
              if m.get(name) is Some(sym) {
                self.emit_ref(constr_id.loc, sym, syntax_kind=19)
              } else if self.ctx.using_aliases.get(self.file.pkg_dir) is Some(u) {
                if u.get(name) is Some(usym) {
                  self.emit_ref(constr_id.loc, usym, syntax_kind=19)
                }
              }
            None => ()
          }
      }
      for t in tys {
        self.resolve_type(t)
      }
    }
    Object(constr_id) =>
      match constr_id.id {
        Dot(pkg~, id~) => {
          let sym = self.resolve_pkg_ident_symbol(pkg, id, Type)
          self.emit_ref(constr_id.loc, sym, syntax_kind=19)
        }
        Ident(name~) =>
          match self.ctx.pkg_exports.get(self.cur_pkg) {
            Some(m) =>
              if m.get(name) is Some(sym) {
                self.emit_ref(constr_id.loc, sym, syntax_kind=19)
              }
            None => ()
          }
      }
  }
}

///|
fn ResolverState::resolve_pattern(
  self : ResolverState,
  pat : @syntax.Pattern,
  hint_ty : String,
) -> Unit {
  match pat {
    Var(b) => self.bind_local(b.name, b.loc, hint_ty)
    Alias(pat~, alias_~, ..) => {
      self.resolve_pattern(pat, hint_ty)
      self.bind_local(alias_.name, alias_.loc, hint_ty)
    }
    Constraint(pat~, ty~, ..) => {
      self.resolve_type(ty)
      let tkey = type_to_key(self.ctx, self.file.pkg_dir, self.file.role, ty)
      self.resolve_pattern(pat, tkey)
    }
    Tuple(pats~, ..) =>
      for p in pats {
        self.resolve_pattern(p, "")
      }
    Constr(constr~, args~, ..) => {
      ignore(self.resolve_constr(constr))
      if args is Some(alist) {
        for a in alist {
          self.resolve_pattern(a.pat, "")
        }
      }
    }
    Record(fields~, ..) =>
      for f in fields {
        self.resolve_pattern(f.pattern, "")
      }
    Or(pat1~, pat2~, ..) => {
      self.resolve_pattern(pat1, hint_ty)
      self.resolve_pattern(pat2, "")
    }
    With(pat~, bindings~, ..) => {
      self.resolve_pattern(pat, hint_ty)
      for pair in bindings {
        self.bind_local(pair.0.name, pair.0.loc, "")
        ignore(self.resolve_expr(pair.1))
      }
    }
    _ => ()
  }
}

///|
fn ResolverState::resolve_constr(
  self : ResolverState,
  constr : @syntax.Constructor,
) -> String {
  match constr.extra_info {
    TypeName(tn) => {
      let (sym, tname) = resolve_pkg_symbol_from_type_name(
        self.ctx,
        self.file,
        tn,
      )
      self.emit_ref(constr.loc, sym, syntax_kind=19)
      self.cur_pkg + "::" + tname
    }
    TypeNameWithConstrPackage(type_name~, pkg~) => {
      let target_pkg = self.imports.get(pkg).unwrap_or(pkg)
      let (_, tname) = long_ident_parts(type_name.name)
      let sym = format_pkg_symbol(self.ctx, target_pkg, [
        { name: tname, disambiguator: "", suffix: Type, },
      ])
      self.emit_ref(constr.loc, sym, syntax_kind=19)
      target_pkg + "::" + tname
    }
    Package(pkg) => {
      let sym = self.resolve_pkg_ident_symbol(pkg, constr.name.name, Type)
      self.emit_ref(constr.loc, sym, syntax_kind=19)
      ""
    }
    _ => ""
  }
}

///|
fn split_type_key(key : String) -> (String, String)? {
  match key.rev_find("::") {
    Some(idx) => {
      let pkg = key.clamped_view(start=0, end=idx).to_owned()
      let ty = key.clamped_view(start=idx + 2, end=key.length()).to_owned()
      Some((pkg, ty))
    }
    None => None
  }
}

///|
fn ResolverState::resolve_method_call(
  self : ResolverState,
  recv_ty : String,
  method_name : String,
  loc : @basic.Location,
) -> String {
  // 1. Exact lookup using inferred receiver type (Rules T1-T4)
  if !recv_ty.is_empty() {
    if split_type_key(recv_ty) is Some((pkg, tname)) {
      if self.ctx.pkg_methods.get(pkg) is Some(by_ty) {
        if by_ty.get(tname) is Some(by_m) {
          if by_m.get(method_name) is Some(sym) {
            self.emit_ref(loc, sym, syntax_kind=15)
            match self.ctx.pkg_ret_types.get(pkg) {
              Some(rmap) =>
                return rmap.get(tname + "::" + method_name).unwrap_or("")
              None => return ""
            }
          }
        }
      }
      // Fallback exact symbol construction for external known typed receiver
      let sym = format_pkg_symbol(self.ctx, pkg, [
        { name: tname, disambiguator: "", suffix: Type, },
        { name: method_name, disambiguator: "", suffix: Method, },
      ])
      self.emit_ref(loc, sym, syntax_kind=15)
      return ""
    }
  }

  // 2. Scoped ambiguity-guarded lookup when receiver type is unknown
  if is_method_stopword(method_name) {
    return ""
  }
  let candidates = self.ctx.method_by_name.get(method_name).unwrap_or([])
  if candidates.is_empty() {
    return ""
  }
  let allowed_pkgs : Map[String, Bool] = Map([(self.cur_pkg, true)])
  for _, target_pkg in self.imports {
    allowed_pkgs[target_pkg] = true
  }
  let scoped : Array[(String, String, String)] = []
  for c in candidates {
    if allowed_pkgs.contains(c.0) {
      scoped.push(c)
    }
  }
  if scoped.length() == 1 ||
    (
      scoped.length() > 1 &&
      scoped.length() <= self.options.max_ambiguous_candidates
    ) {
    // Only emit when strictly scoped and bounded (never poison graph with universal methods)
    let chosen = scoped[0]
    self.emit_ref(loc, chosen.2, syntax_kind=15)
    match self.ctx.pkg_ret_types.get(chosen.0) {
      Some(rmap) => rmap.get(chosen.1 + "::" + method_name).unwrap_or("")
      None => ""
    }
  } else {
    ""
  }
}

///|
fn ResolverState::resolve_var(
  self : ResolverState,
  v : @syntax.Var,
  is_write~ : Bool = false,
) -> String {
  match v.name {
    Dot(pkg~, id~) => {
      let sym = self.resolve_pkg_ident_symbol(pkg, id, Method)
      self.emit_ref(v.loc, sym, is_write~, syntax_kind=15)
      let target_pkg = self.imports.get(pkg).unwrap_or(pkg)
      match self.ctx.pkg_ret_types.get(target_pkg) {
        Some(rmap) => rmap.get(id).unwrap_or("")
        None => ""
      }
    }
    Ident(name~) => {
      if self.lookup_local(name) is Some(lsym) {
        self.emit_ref(v.loc, lsym, is_write~, syntax_kind=12)
        return self.lookup_local_type(name).unwrap_or("")
      }
      match self.ctx.pkg_exports.get(self.cur_pkg) {
        Some(m) =>
          if m.get(name) is Some(gsym) {
            self.emit_ref(v.loc, gsym, is_write~, syntax_kind=15)
            match self.ctx.pkg_ret_types.get(self.cur_pkg) {
              Some(rmap) => return rmap.get(name).unwrap_or("")
              None => return ""
            }
          }
        None => ()
      }
      if self.ctx.using_aliases.get(self.file.pkg_dir) is Some(u) {
        if u.get(name) is Some(usym) {
          self.emit_ref(v.loc, usym, is_write~, syntax_kind=15)
        }
      }
      ""
    }
  }
}

///|
fn ResolverState::resolve_func(
  self : ResolverState,
  func : @syntax.Func,
  owner_ty : String,
) -> Unit {
  self.push_frame()
  for p in func.parameters {
    match p {
      Positional(binder~, ty~)
      | Labelled(binder~, ty~)
      | QuestionOptional(binder~, ty~) => {
        if ty is Some(t) {
          self.resolve_type(t)
        }
        let tkey = match ty {
          Some(t) => type_to_key(self.ctx, self.file.pkg_dir, self.file.role, t)
          None =>
            if binder.name == "self" && !owner_ty.is_empty() {
              self.cur_pkg + "::" + owner_ty
            } else {
              ""
            }
        }
        self.bind_local(binder.name, binder.loc, tkey)
      }
      Optional(binder~, default~, ty~) => {
        if ty is Some(t) {
          self.resolve_type(t)
        }
        ignore(self.resolve_expr(default))
        let tkey = match ty {
          Some(t) => type_to_key(self.ctx, self.file.pkg_dir, self.file.role, t)
          None => ""
        }
        self.bind_local(binder.name, binder.loc, tkey)
      }
      DiscardPositional(ty~, ..) => if ty is Some(t) { self.resolve_type(t) }
    }
  }
  if func.return_type is Some(rt) {
    self.resolve_type(rt)
  }
  ignore(self.resolve_expr(func.body))
  self.pop_frame()
}

///|
/// Traverse an expression tree, emitting references and returning inferred `TypeHint` key.
fn ResolverState::resolve_expr(
  self : ResolverState,
  expr : @syntax.Expr,
) -> String {
  match expr {
    Ident(id~, ..) => self.resolve_var(id)
    Constant(c~, ..) =>
      match c {
        String(_) => "moonbitlang/core/builtin::String"
        Bytes(_) => "moonbitlang/core/builtin::Bytes"
        _ => ""
      }
    Constr(constr~, ..) => self.resolve_constr(constr)
    Constraint(expr~, ty~, ..) => {
      ignore(self.resolve_expr(expr))
      self.resolve_type(ty)
      type_to_key(self.ctx, self.file.pkg_dir, self.file.role, ty)
    }
    Method(type_name~, method_name~, ..) => {
      let (tsym, tname) = resolve_pkg_symbol_from_type_name(
        self.ctx,
        self.file,
        type_name,
      )
      self.emit_ref(type_name.loc, tsym, syntax_kind=19)
      let target_pkg = match type_name.name {
        Dot(pkg~, ..) => self.imports.get(pkg).unwrap_or(pkg)
        Ident(_) => self.cur_pkg
      }
      let msym = format_pkg_symbol(self.ctx, target_pkg, [
        { name: tname, disambiguator: "", suffix: Type, },
        { name: method_name.name, disambiguator: "", suffix: Method, },
      ])
      self.emit_ref(method_name.loc, msym, syntax_kind=15)
      match self.ctx.pkg_ret_types.get(target_pkg) {
        Some(rmap) => rmap.get(tname + "::" + method_name.name).unwrap_or("")
        None => ""
      }
    }
    Apply(func~, args~, ..) => {
      let ret = self.resolve_expr(func)
      for a in args {
        ignore(self.resolve_expr(a.value))
      }
      ret
    }
    DotApply(self=recv, method_name~, args~, return_self~, ..) => {
      let recv_ty = self.resolve_expr(recv)
      for a in args {
        ignore(self.resolve_expr(a.value))
      }
      let ret = self.resolve_method_call(
        recv_ty,
        method_name.name,
        method_name.loc,
      )
      if return_self && !recv_ty.is_empty() {
        recv_ty
      } else {
        ret
      }
    }
    Field(record~, ..) => {
      ignore(self.resolve_expr(record))
      ""
    }
    Mutate(record~, field~, ..) => {
      ignore(self.resolve_expr(record))
      ignore(self.resolve_expr(field))
      ""
    }
    Record(type_name~, fields~, ..) => {
      let ty_key = match type_name {
        Some(tn) => {
          let (sym, tname) = resolve_pkg_symbol_from_type_name(
            self.ctx,
            self.file,
            tn,
          )
          self.emit_ref(tn.loc, sym, syntax_kind=19)
          let pkg = match tn.name {
            Dot(pkg~, ..) => self.imports.get(pkg).unwrap_or(pkg)
            Ident(_) => self.cur_pkg
          }
          pkg + "::" + tname
        }
        None => ""
      }
      for fd in fields {
        ignore(self.resolve_expr(fd.expr))
      }
      ty_key
    }
    RecordUpdate(type_name~, record~, fields~, ..) => {
      let rty = self.resolve_expr(record)
      if type_name is Some(tn) {
        let (sym, _) = resolve_pkg_symbol_from_type_name(
          self.ctx,
          self.file,
          tn,
        )
        self.emit_ref(tn.loc, sym, syntax_kind=19)
      }
      for fd in fields {
        ignore(self.resolve_expr(fd.expr))
      }
      rty
    }
    Infix(lhs~, rhs~, ..) => {
      ignore(self.resolve_expr(lhs))
      ignore(self.resolve_expr(rhs))
      ""
    }
    Unary(expr=inner, ..) | Group(expr=inner, ..) => self.resolve_expr(inner)
    Array(exprs~, ..) => {
      for e in exprs {
        ignore(self.resolve_expr(e))
      }
      "moonbitlang/core/builtin::Array"
    }
    ArraySpread(elems~, ..) => {
      for el in elems {
        match el {
          Regular(e) | Spread(expr=e, ..) => ignore(self.resolve_expr(e))
        }
      }
      "moonbitlang/core/builtin::Array"
    }
    ArrayGet(array~, index~, ..) => {
      ignore(self.resolve_expr(array))
      ignore(self.resolve_expr(index))
      ""
    }
    ArrayGetSlice(array~, start_index~, end_index~, ..) => {
      ignore(self.resolve_expr(array))
      if start_index is Some(s) {
        ignore(self.resolve_expr(s))
      }
      if end_index is Some(e) {
        ignore(self.resolve_expr(e))
      }
      ""
    }
    ArraySet(array~, index~, value~, ..) => {
      ignore(self.resolve_expr(array))
      ignore(self.resolve_expr(index))
      ignore(self.resolve_expr(value))
      ""
    }
    ArrayAugmentedSet(array~, index~, value~, ..) => {
      ignore(self.resolve_expr(array))
      ignore(self.resolve_expr(index))
      ignore(self.resolve_expr(value))
      ""
    }
    Tuple(exprs~, ..) => {
      for e in exprs {
        ignore(self.resolve_expr(e))
      }
      ""
    }
    Let(pattern~, expr=rhs, body~, ..) => {
      let rhs_ty = self.resolve_expr(rhs)
      self.push_frame()
      self.resolve_pattern(pattern, rhs_ty)
      let body_ty = self.resolve_expr(body)
      self.pop_frame()
      body_ty
    }
    LetMut(binder~, ty~, expr=rhs, body~, ..) => {
      if ty is Some(t) {
        self.resolve_type(t)
      }
      let rhs_ty = self.resolve_expr(rhs)
      let hint = match ty {
        Some(t) => type_to_key(self.ctx, self.file.pkg_dir, self.file.role, t)
        None => rhs_ty
      }
      self.push_frame()
      self.bind_local(binder.name, binder.loc, hint)
      let body_ty = self.resolve_expr(body)
      self.pop_frame()
      body_ty
    }
    LetFn(name~, func~, body~, ..) => {
      self.push_frame()
      self.bind_local(name.name, name.loc, "")
      self.resolve_func(func, "")
      let body_ty = self.resolve_expr(body)
      self.pop_frame()
      body_ty
    }
    LetAnd(bindings~, body~, ..) => {
      self.push_frame()
      for b in bindings {
        self.bind_local(b.0.name, b.0.loc, "")
        if b.1 is Some(t) {
          self.resolve_type(t)
        }
        self.resolve_func(b.2, "")
      }
      let body_ty = self.resolve_expr(body)
      self.pop_frame()
      body_ty
    }
    Assign(var_~, expr=rhs, ..) => {
      ignore(self.resolve_var(var_, is_write=true))
      ignore(self.resolve_expr(rhs))
      ""
    }
    Sequence(exprs~, last_expr~, ..) => {
      for e in exprs {
        ignore(self.resolve_expr(e))
      }
      self.resolve_expr(last_expr)
    }
    If(cond~, ifso~, ifnot~, ..) => {
      ignore(self.resolve_expr(cond))
      let t = self.resolve_expr(ifso)
      if ifnot is Some(else_e) {
        ignore(self.resolve_expr(else_e))
      }
      t
    }
    Guard(cond~, otherwise~, body~, ..) => {
      ignore(self.resolve_expr(cond))
      if otherwise is Some(o) {
        ignore(self.resolve_expr(o))
      }
      self.resolve_expr(body)
    }
    Is(expr=e, pat~, ..) => {
      let ety = self.resolve_expr(e)
      self.resolve_pattern(pat, ety)
      ""
    }
    Match(expr=scrut, cases~, ..) => {
      let sty = self.resolve_expr(scrut)
      for c in cases {
        self.push_frame()
        self.resolve_pattern(c.pattern, sty)
        if c.guard_ is Some(g) {
          ignore(self.resolve_expr(g))
        }
        ignore(self.resolve_expr(c.body))
        self.pop_frame()
      }
      ""
    }
    While(loop_cond~, loop_body~, while_else~, ..) => {
      ignore(self.resolve_expr(loop_cond))
      ignore(self.resolve_expr(loop_body))
      if while_else is Some(e) {
        ignore(self.resolve_expr(e))
      }
      ""
    }
    For(binders~, condition~, continue_block~, body~, for_else~, ..) => {
      self.push_frame()
      for b in binders {
        let bt = self.resolve_expr(b.1)
        self.bind_local(b.0.name, b.0.loc, bt)
      }
      if condition is Some(c) {
        ignore(self.resolve_expr(c))
      }
      ignore(self.resolve_expr(body))
      for cb in continue_block {
        ignore(self.resolve_expr(cb.1))
      }
      if for_else is Some(fe) {
        ignore(self.resolve_expr(fe))
      }
      self.pop_frame()
      ""
    }
    ForEach(patterns~, expr=seq, init~, continue_block~, body~, else_block~, ..) => {
      ignore(self.resolve_expr(seq))
      self.push_frame()
      for p in patterns {
        self.resolve_pattern(p, "")
      }
      for ini in init {
        let it = self.resolve_expr(ini.1)
        self.bind_local(ini.0.name, ini.0.loc, it)
      }
      ignore(self.resolve_expr(body))
      for cb in continue_block {
        ignore(self.resolve_expr(cb.1))
      }
      if else_block is Some(eb) {
        ignore(self.resolve_expr(eb))
      }
      self.pop_frame()
      ""
    }
    Try(body~, catch_~, try_else~, ..) => {
      let bt = self.resolve_expr(body)
      for c in catch_ {
        self.push_frame()
        self.resolve_pattern(c.pattern, "")
        if c.guard_ is Some(g) {
          ignore(self.resolve_expr(g))
        }
        ignore(self.resolve_expr(c.body))
        self.pop_frame()
      }
      if try_else is Some(te) {
        for c in te {
          self.push_frame()
          self.resolve_pattern(c.pattern, "")
          ignore(self.resolve_expr(c.body))
          self.pop_frame()
        }
      }
      bt
    }
    TryOperator(body~, ..) => self.resolve_expr(body)
    Function(func~, ..) => {
      self.resolve_func(func, "")
      ""
    }
    As(expr=inner, trait_~, ..) => {
      let it = self.resolve_expr(inner)
      let (tsym, _) = resolve_pkg_symbol_from_type_name(
        self.ctx,
        self.file,
        trait_,
      )
      self.emit_ref(trait_.loc, tsym, syntax_kind=19)
      it
    }
    Return(return_value~, ..) => {
      if return_value is Some(v) {
        ignore(self.resolve_expr(v))
      }
      ""
    }
    Raise(err_value~, ..) => {
      ignore(self.resolve_expr(err_value))
      ""
    }
    Pipe(lhs~, rhs~, ..) | RevPipe(lhs~, rhs~, ..) => {
      ignore(self.resolve_expr(lhs))
      self.resolve_expr(rhs)
    }
    LabelledBlock(body~, ..) => self.resolve_expr(body)
    Defer(expr=d, body~, ..) | ErrDefer(expr=d, body~, ..) => {
      ignore(self.resolve_expr(d))
      self.resolve_expr(body)
    }
    Interp(elems~, ..) | BytesInterp(elems~, ..) => {
      for el in elems {
        if el is Expr(expr=inner, ..) {
          ignore(self.resolve_expr(inner))
        }
      }
      "moonbitlang/core/builtin::String"
    }
    Map(elems~, ..) => {
      for el in elems {
        ignore(self.resolve_expr(el.expr))
      }
      ""
    }
    Break(arg~, ..) => {
      if arg is Some(a) {
        ignore(self.resolve_expr(a))
      }
      ""
    }
    Continue(args~, ..) => {
      for a in args {
        ignore(self.resolve_expr(a))
      }
      ""
    }
    _ => ""
  }
}

///|
/// Stage 4: Lexical scope & local type propagation reference resolution pass.
pub fn resolve_references(
  ctx : WorkspaceIndexContext,
  file : SourceFileInput,
  impls : @list.List[@syntax.Impl],
  occurrences : Array[@scip_model.Occurrence],
  options : IndexOptions,
) -> Unit {
  let cur_pkg = compute_full_pkg_path(ctx.mod_meta, file.pkg_dir)
  let imports = match ctx.pkg_scopes.get(file.pkg_dir) {
    Some(sc) => sc.imports_for_role(file.role)
    None => Map([])
  }
  let test_flag = match file.role {
    Normal => 0
    BlackboxTest | WhiteboxTest => @scip_model.ROLE_TEST
  }
  let st : ResolverState = {
    ctx,
    file,
    cur_pkg,
    imports,
    occurrences,
    options,
    test_flag,
    scopes: [],
    next_local_id: 0,
  }

  for item in impls {
    match item {
      TopTypeDef(td) =>
        match td.components {
          Record(fields~, ..) =>
            for fd in fields {
              st.resolve_type(fd.ty)
            }
          Variant(constrs) | Error(EnumPayload(constrs)) =>
            for cd in constrs {
              if cd.args is Some(cparams) {
                for cp in cparams {
                  st.resolve_type(cp.ty)
                }
              }
            }
          Alias(ty) => st.resolve_type(ty)
          TupleStruct(tys) =>
            for t in tys {
              st.resolve_type(t)
            }
          _ => ()
        }
      TopFuncDef(fun_decl~, decl_body~, ..) => {
        st.push_frame()
        let owner_ty = match fun_decl.type_name {
          Some(tn) => {
            let (tsym, tname) = resolve_pkg_symbol_from_type_name(ctx, file, tn)
            st.emit_ref(tn.loc, tsym, syntax_kind=19)
            tname
          }
          None => ""
        }
        if fun_decl.decl_params is Some(params) {
          for p in params {
            match p {
              Positional(binder~, ty~)
              | Labelled(binder~, ty~)
              | QuestionOptional(binder~, ty~) => {
                if ty is Some(t) {
                  st.resolve_type(t)
                }
                let tkey = match ty {
                  Some(t) => type_to_key(ctx, file.pkg_dir, file.role, t)
                  None =>
                    if binder.name == "self" && !owner_ty.is_empty() {
                      cur_pkg + "::" + owner_ty
                    } else {
                      ""
                    }
                }
                st.bind_local(binder.name, binder.loc, tkey)
              }
              Optional(binder~, default~, ty~) => {
                if ty is Some(t) {
                  st.resolve_type(t)
                }
                ignore(st.resolve_expr(default))
                let tkey = match ty {
                  Some(t) => type_to_key(ctx, file.pkg_dir, file.role, t)
                  None => ""
                }
                st.bind_local(binder.name, binder.loc, tkey)
              }
              DiscardPositional(ty~, ..) =>
                if ty is Some(t) {
                  st.resolve_type(t)
                }
            }
          }
        }
        if fun_decl.return_type is Some(rt) {
          st.resolve_type(rt)
        }
        if decl_body is DeclBody(expr~) {
          ignore(st.resolve_expr(expr))
        }
        st.pop_frame()
      }
      TopImpl(self_ty~, trait_~, params~, ret_ty~, body~, ..) => {
        st.push_frame()
        let owner_ty = match self_ty {
          Some(t) => {
            st.resolve_type(t)
            match t {
              Name(constr_id~, ..) => long_ident_parts(constr_id.id).1
              _ => ""
            }
          }
          None => ""
        }
        let (tr_sym, _) = resolve_pkg_symbol_from_type_name(ctx, file, trait_)
        st.emit_ref(trait_.loc, tr_sym, syntax_kind=19)
        for p in params {
          if p is Positional(binder~, ty~) {
            if ty is Some(t) {
              st.resolve_type(t)
            }
            let tkey = match ty {
              Some(t) => type_to_key(ctx, file.pkg_dir, file.role, t)
              None =>
                if binder.name == "self" && !owner_ty.is_empty() {
                  cur_pkg + "::" + owner_ty
                } else {
                  ""
                }
            }
            st.bind_local(binder.name, binder.loc, tkey)
          }
        }
        if ret_ty is Some(rt) {
          st.resolve_type(rt)
        }
        if body is DeclBody(expr~) {
          ignore(st.resolve_expr(expr))
        }
        st.pop_frame()
      }
      TopTrait(tr) =>
        for m in tr.methods {
          for p in m.params {
            match p {
              Positional(ty~, ..)
              | Labelled(ty~, ..)
              | QuestionOptional(ty~, ..)
              | DiscardPositional(ty~, ..)
              | Optional(ty~, ..) => if ty is Some(t) { st.resolve_type(t) }
            }
          }
          if m.return_type is Some(rt) {
            st.resolve_type(rt)
          }
        }
      TopLetDef(ty~, expr~, ..) => {
        if ty is Some(t) {
          st.resolve_type(t)
        }
        ignore(st.resolve_expr(expr))
      }
      TopTest(expr~, ..) | TopExpr(expr~, ..) => ignore(st.resolve_expr(expr))
      TopView(source_ty~, parameters~, body~, ..) => {
        st.push_frame()
        st.resolve_type(source_ty)
        for p in parameters {
          if p is Positional(binder~, ty~) {
            let tkey = match ty {
              Some(t) => {
                st.resolve_type(t)
                type_to_key(ctx, file.pkg_dir, file.role, t)
              }
              None => ""
            }
            st.bind_local(binder.name, binder.loc, tkey)
          }
        }
        ignore(st.resolve_expr(body))
        st.pop_frame()
      }
      TopImplRelation(self_ty~, trait_~, ..) => {
        st.resolve_type(self_ty)
        let (tr_sym, _) = resolve_pkg_symbol_from_type_name(ctx, file, trait_)
        st.emit_ref(trait_.loc, tr_sym, syntax_kind=19)
      }
      _ => ()
    }
  }
}
