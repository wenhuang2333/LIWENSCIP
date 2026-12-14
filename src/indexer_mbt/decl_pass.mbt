///|
fn loc_to_scip_range(loc : @basic.Location) -> @span.ScipRange {
  let sl = if loc.start.lnum > 0 { loc.start.lnum - 1 } else { 0 }
  let el = if loc.end.lnum > 0 { loc.end.lnum - 1 } else { 0 }
  let sc = loc.start.cnum - loc.start.bol
  let ec = loc.end.cnum - loc.end.bol
  {
    start_line: sl,
    start_char: if sc < 0 {
      0
    } else {
      sc
    },
    end_line: el,
    end_char: if ec < 0 {
      0
    } else {
      ec
    },
  }
}

///|
fn merge_loc(a : @basic.Location, b : @basic.Location) -> @basic.Location {
  a.merge(b)
}

///|
fn enclosing_with_attrs_and_doc(
  base_loc : @basic.Location,
  attrs : @list.List[@attribute.Attribute],
  doc : @syntax.DocString,
) -> @basic.Location {
  let mut loc = base_loc
  for a in attrs {
    loc = merge_loc(a.loc, loc)
  }
  ignore(doc)
  loc
}

///|
pub fn build_mbt_symbol(
  mod_meta : ModuleMeta,
  pkg_dir : String,
  descs : Array[@scip_symbol.Descriptor],
) -> String {
  let descriptors : Array[@scip_symbol.Descriptor] = []
  let eff_dir = if !mod_meta.source_root.is_empty() &&
    pkg_dir.has_prefix(mod_meta.source_root + "/") {
    pkg_dir
    .clamped_view(start=mod_meta.source_root.length() + 1, end=pkg_dir.length())
    .to_owned()
  } else if pkg_dir == mod_meta.source_root {
    ""
  } else {
    pkg_dir
  }
  if !eff_dir.is_empty() {
    for part in eff_dir.split("/") {
      let s = part.to_owned()
      if !s.is_empty() {
        descriptors.push({ name: s, disambiguator: "", suffix: Namespace, })
      }
    }
  } else {
    descriptors.push({
      name: default_pkg_alias(mod_meta.name),
      disambiguator: "",
      suffix: Namespace,
    })
  }
  for d in descs {
    descriptors.push(d)
  }
  @scip_symbol.format_symbol(
    Global({
      scheme: "scip-liwen",
      pkg: {
        manager: "mooncakes",
        name: mod_meta.name,
        version: mod_meta.version,
      },
      descriptors,
    }),
  )
}

///|
fn long_ident_parts(id : @syntax.LongIdent) -> (String?, String) {
  match id {
    Ident(name~) => (None, name)
    Dot(pkg~, id~) => (Some(pkg), id)
  }
}

///|
fn resolve_pkg_symbol_from_type_name(
  ctx : WorkspaceIndexContext,
  file : SourceFileInput,
  tn : @syntax.TypeName,
) -> (String, String) {
  let cur_pkg = compute_full_pkg_path(ctx.mod_meta, file.pkg_dir)
  let (pkg_opt, name) = long_ident_parts(tn.name)
  match pkg_opt {
    Some(alias_) => {
      let target_pkg = match ctx.pkg_scopes.get(file.pkg_dir) {
        Some(sc) => sc.imports_for_role(file.role).get(alias_).unwrap_or(alias_)
        None => alias_
      }
      let sym = match ctx.pkg_exports.get(target_pkg) {
        Some(m) =>
          m
          .get(name)
          .unwrap_or(
            format_pkg_symbol(ctx, target_pkg, [
              { name, disambiguator: "", suffix: Type, },
            ]),
          )
        None =>
          format_pkg_symbol(ctx, target_pkg, [
            { name, disambiguator: "", suffix: Type, },
          ])
      }
      (sym, name)
    }
    None => {
      let sym = match ctx.pkg_exports.get(cur_pkg) {
        Some(m) =>
          m
          .get(name)
          .unwrap_or(
            build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
              { name, disambiguator: "", suffix: Type, },
            ]),
          )
        None =>
          build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
            { name, disambiguator: "", suffix: Type, },
          ])
      }
      (sym, name)
    }
  }
}

///|
/// Stage 3: Collect top-level declarations across all 12 `@syntax.Impl` kinds and register package tables.
pub fn collect_declarations(
  ctx : WorkspaceIndexContext,
  file : SourceFileInput,
  impls : @list.List[@syntax.Impl],
  occurrences : Array[@scip_model.Occurrence],
  symbols : Array[@scip_model.SymbolInfo],
) -> Unit {
  let cur_pkg = compute_full_pkg_path(ctx.mod_meta, file.pkg_dir)
  let role_mask = match file.role {
    Normal => @scip_model.ROLE_DEFINITION
    BlackboxTest | WhiteboxTest =>
      @scip_model.ROLE_DEFINITION | @scip_model.ROLE_TEST
  }

  let emit_def = fn(
    range : @span.ScipRange,
    enc : @span.ScipRange,
    sym : String,
    kind : Int32,
    display_name : String,
    syntax_kind : Int32,
    relationships : Array[@scip_model.Relationship],
    enclosing_symbol : String,
  ) {
    occurrences.push({
      range,
      symbol: sym,
      symbol_roles: @scip_model.SymbolRoles(role_mask),
      override_documentation: [],
      syntax_kind,
      diagnostics: [],
      enclosing_range: Some(enc),
    })
    symbols.push({
      symbol: sym,
      documentation: [],
      relationships,
      kind,
      display_name,
      signature_documentation: None,
      enclosing_symbol,
    })
  }

  for item in impls {
    match item {
      TopTypeDef(td) => {
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: td.tycon, disambiguator: "", suffix: Type, },
        ])
        register_export(ctx, cur_pkg, td.tycon, sym)
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(td.loc, td.attrs, td.doc),
        )
        let id_range = loc_to_scip_range(td.tycon_loc)
        let kind = match td.components {
          Record(..) => @scip_model.KIND_STRUCT
          Variant(_) => @scip_model.KIND_ENUM
          Error(_) => @scip_model.KIND_ERROR
          Alias(_) => @scip_model.KIND_TYPE_ALIAS
          _ => @scip_model.KIND_TYPE
        }
        emit_def(id_range, enc, sym, kind, td.tycon, 19, [], "")
        match td.components {
          Record(fields~, ..) =>
            for fd in fields {
              let fsym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
                { name: td.tycon, disambiguator: "", suffix: Type, },
                { name: fd.name.label, disambiguator: "", suffix: Term, },
              ])
              emit_def(
                loc_to_scip_range(fd.name.loc),
                loc_to_scip_range(fd.loc),
                fsym,
                @scip_model.KIND_FIELD,
                fd.name.label,
                6,
                [],
                sym,
              )
            }
          Variant(constrs) =>
            for cd in constrs {
              let csym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
                { name: td.tycon, disambiguator: "", suffix: Type, },
                { name: cd.name.name, disambiguator: "", suffix: Term, },
              ])
              emit_def(
                loc_to_scip_range(cd.name.loc),
                loc_to_scip_range(cd.loc),
                csym,
                @scip_model.KIND_ENUM_MEMBER,
                cd.name.name,
                9,
                [],
                sym,
              )
            }
          Error(EnumPayload(constrs)) =>
            for cd in constrs {
              let csym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
                { name: td.tycon, disambiguator: "", suffix: Type, },
                { name: cd.name.name, disambiguator: "", suffix: Term, },
              ])
              emit_def(
                loc_to_scip_range(cd.name.loc),
                loc_to_scip_range(cd.loc),
                csym,
                @scip_model.KIND_ENUM_MEMBER,
                cd.name.name,
                9,
                [],
                sym,
              )
            }
          _ => ()
        }
      }
      TopFuncDef(fun_decl~, loc~, ..) => {
        let descs : Array[@scip_symbol.Descriptor] = []
        let mut kind = @scip_model.KIND_FUNCTION
        let mut owner_ty = ""
        if fun_decl.type_name is Some(tn) {
          let (_, ty_name) = long_ident_parts(tn.name)
          owner_ty = ty_name
          descs.push({ name: ty_name, disambiguator: "", suffix: Type, })
          kind = @scip_model.KIND_METHOD
        }
        descs.push({
          name: fun_decl.name.name,
          disambiguator: "",
          suffix: Method,
        })
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, descs)
        if owner_ty.is_empty() {
          register_export(ctx, cur_pkg, fun_decl.name.name, sym)
        } else {
          register_method(ctx, cur_pkg, owner_ty, fun_decl.name.name, sym)
        }
        if fun_decl.return_type is Some(rt) {
          let rkey = type_to_key(ctx, file.pkg_dir, file.role, rt)
          let fn_key = if owner_ty.is_empty() {
            fun_decl.name.name
          } else {
            owner_ty + "::" + fun_decl.name.name
          }
          register_ret_type(ctx, cur_pkg, fn_key, rkey)
        }
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(loc, fun_decl.attrs, fun_decl.doc),
        )
        let id_range = loc_to_scip_range(fun_decl.name.loc)
        emit_def(id_range, enc, sym, kind, fun_decl.name.name, 16, [], "")
      }
      TopTrait(tr) => {
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: tr.name.name, disambiguator: "", suffix: Type, },
        ])
        register_export(ctx, cur_pkg, tr.name.name, sym)
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(tr.loc, tr.attrs, tr.doc),
        )
        let id_range = loc_to_scip_range(tr.name.loc)
        emit_def(
          id_range,
          enc,
          sym,
          @scip_model.KIND_TRAIT,
          tr.name.name,
          19,
          [],
          "",
        )
        for m in tr.methods {
          let msym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
            { name: tr.name.name, disambiguator: "", suffix: Type, },
            { name: m.name.name, disambiguator: "", suffix: Method, },
          ])
          register_method(ctx, cur_pkg, tr.name.name, m.name.name, msym)
          emit_def(
            loc_to_scip_range(m.name.loc),
            loc_to_scip_range(m.loc),
            msym,
            @scip_model.KIND_TRAIT_METHOD,
            m.name.name,
            16,
            [],
            sym,
          )
        }
      }
      TopImpl(self_ty~, trait_~, method_name~, loc~, attrs~, doc~, ..) => {
        let (tr_sym, tr_name) = resolve_pkg_symbol_from_type_name(
          ctx, file, trait_,
        )
        let tr_method_sym = match trait_.name {
          Ident(_) =>
            format_pkg_symbol(ctx, cur_pkg, [
              { name: tr_name, disambiguator: "", suffix: Type, },
              { name: method_name.name, disambiguator: "", suffix: Method, },
            ])
          Dot(pkg~, ..) => {
            let target_pkg = match ctx.pkg_scopes.get(file.pkg_dir) {
              Some(sc) => sc.imports_for_role(file.role).get(pkg).unwrap_or(pkg)
              None => pkg
            }
            format_pkg_symbol(ctx, target_pkg, [
              { name: tr_name, disambiguator: "", suffix: Type, },
              { name: method_name.name, disambiguator: "", suffix: Method, },
            ])
          }
        }
        let self_ty_name = match self_ty {
          Some(Name(constr_id~, ..)) => {
            let (_, n) = long_ident_parts(constr_id.id)
            n
          }
          _ => "Self"
        }
        let impl_sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: self_ty_name, disambiguator: "", suffix: Type, },
          { name: method_name.name, disambiguator: tr_name, suffix: Method, },
        ])
        register_method(ctx, cur_pkg, self_ty_name, method_name.name, impl_sym)
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(loc, attrs, doc),
        )
        let id_range = loc_to_scip_range(method_name.loc)
        emit_def(
          id_range,
          enc,
          impl_sym,
          @scip_model.KIND_METHOD,
          method_name.name,
          16,
          [
            {
              symbol: tr_method_sym,
              is_reference: true,
              is_implementation: true,
              is_type_definition: false,
              is_definition: false,
            },
          ],
          "",
        )
        // Link self_ty -> trait_
        if self_ty is Some(Name(constr_id~, ..)) {
          let (_, st_name) = long_ident_parts(constr_id.id)
          let self_sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
            { name: st_name, disambiguator: "", suffix: Type, },
          ])
          symbols.push({
            symbol: self_sym,
            documentation: [],
            relationships: [
              {
                symbol: tr_sym,
                is_reference: false,
                is_implementation: true,
                is_type_definition: false,
                is_definition: false,
              },
            ],
            kind: @scip_model.KIND_STRUCT,
            display_name: st_name,
            signature_documentation: None,
            enclosing_symbol: "",
          })
        }
      }
      TopImplRelation(self_ty~, trait_~, ..) => {
        let (tr_sym, _) = resolve_pkg_symbol_from_type_name(ctx, file, trait_)
        if self_ty is Name(constr_id~, ..) {
          let (_, st_name) = long_ident_parts(constr_id.id)
          let self_sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
            { name: st_name, disambiguator: "", suffix: Type, },
          ])
          symbols.push({
            symbol: self_sym,
            documentation: [],
            relationships: [
              {
                symbol: tr_sym,
                is_reference: false,
                is_implementation: true,
                is_type_definition: false,
                is_definition: false,
              },
            ],
            kind: @scip_model.KIND_STRUCT,
            display_name: st_name,
            signature_documentation: None,
            enclosing_symbol: "",
          })
        }
      }
      TopUsing(pkg~, names~, ..) => {
        let target_pkg = match ctx.pkg_scopes.get(file.pkg_dir) {
          Some(sc) =>
            sc.imports_for_role(file.role).get(pkg.name).unwrap_or(pkg.name)
          None => pkg.name
        }
        let umap = match ctx.using_aliases.get(file.pkg_dir) {
          Some(m) => m
          None => {
            let m : Map[String, String] = Map([])
            ctx.using_aliases[file.pkg_dir] = m
            m
          }
        }
        for pair in names {
          let (alias_target, ukind) = pair
          let orig_name = alias_target.binder.name
          let local_name = match alias_target.target {
            Some(lbl) => lbl.name
            None => orig_name
          }
          let suffix : @scip_symbol.DescriptorSuffix = match ukind {
            Value => Method
            Type | Trait => Type
          }
          let target_sym = format_pkg_symbol(ctx, target_pkg, [
            { name: orig_name, disambiguator: "", suffix, },
          ])
          umap[local_name] = target_sym
          occurrences.push({
            range: loc_to_scip_range(alias_target.loc()),
            symbol: target_sym,
            symbol_roles: @scip_model.SymbolRoles(
              @scip_model.ROLE_IMPORT |
              (if (role_mask & @scip_model.ROLE_TEST) != 0 {
                @scip_model.ROLE_TEST
              } else {
                0
              }),
            ),
            override_documentation: [],
            syntax_kind: 15,
            diagnostics: [],
            enclosing_range: None,
          })
        }
      }
      TopExtend(type_name~, trait_~, names~, ..) => {
        let (_, st_name) = long_ident_parts(type_name.name)
        let (tr_sym, _) = resolve_pkg_symbol_from_type_name(ctx, file, trait_)
        for alias_target in names {
          let mname = alias_target.binder.name
          let promoted_sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
            { name: st_name, disambiguator: "", suffix: Type, },
            { name: mname, disambiguator: "", suffix: Method, },
          ])
          register_method(ctx, cur_pkg, st_name, mname, promoted_sym)
          occurrences.push({
            range: loc_to_scip_range(alias_target.loc()),
            symbol: tr_sym,
            symbol_roles: @scip_model.SymbolRoles(@scip_model.ROLE_READ_ACCESS),
            override_documentation: [],
            syntax_kind: 19,
            diagnostics: [],
            enclosing_range: None,
          })
        }
      }
      TopView(
        view_type_name~,
        view_type_loc~,
        view_func_name~,
        loc~,
        attrs~,
        doc~,
        ..
      ) => {
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: view_type_name, disambiguator: "", suffix: Type, },
        ])
        register_export(ctx, cur_pkg, view_type_name, sym)
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(loc, attrs, doc),
        )
        emit_def(
          loc_to_scip_range(view_type_loc),
          enc,
          sym,
          @scip_model.KIND_ENUM,
          view_type_name,
          19,
          [],
          "",
        )
        let fsym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: view_func_name.name, disambiguator: "", suffix: Method, },
        ])
        register_export(ctx, cur_pkg, view_func_name.name, fsym)
        emit_def(
          loc_to_scip_range(view_func_name.loc),
          enc,
          fsym,
          @scip_model.KIND_FUNCTION,
          view_func_name.name,
          16,
          [],
          "",
        )
      }
      TopLetDef(binder~, is_constant~, loc~, attrs~, doc~, ..) => {
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: binder.name, disambiguator: "", suffix: Term, },
        ])
        register_export(ctx, cur_pkg, binder.name, sym)
        let enc = loc_to_scip_range(
          enclosing_with_attrs_and_doc(loc, attrs, doc),
        )
        emit_def(
          loc_to_scip_range(binder.loc),
          enc,
          sym,
          if is_constant {
            @scip_model.KIND_CONSTANT
          } else {
            @scip_model.KIND_VARIABLE
          },
          binder.name,
          9,
          [],
          "",
        )
      }
      TopTest(loc~, attrs~, doc~, ..) => {
        let r = loc_to_scip_range(enclosing_with_attrs_and_doc(loc, attrs, doc))
        let tname = "test_" + (r.start_line + 1).to_string()
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name: tname, disambiguator: "", suffix: Method, },
        ])
        occurrences.push({
          range: r,
          symbol: sym,
          symbol_roles: @scip_model.SymbolRoles(
            @scip_model.ROLE_DEFINITION | @scip_model.ROLE_TEST,
          ),
          override_documentation: [],
          syntax_kind: 16,
          diagnostics: [],
          enclosing_range: Some(r),
        })
      }
      TopExpr(is_main~, loc~, ..) => {
        let r = loc_to_scip_range(loc)
        let name = if is_main {
          "main"
        } else {
          "init_" + (r.start_line + 1).to_string()
        }
        let sym = build_mbt_symbol(ctx.mod_meta, file.pkg_dir, [
          { name, disambiguator: "", suffix: Method, },
        ])
        emit_def(r, r, sym, @scip_model.KIND_FUNCTION, name, 16, [], "")
      }
      TopImport(..) => ()
    }
  }
}
