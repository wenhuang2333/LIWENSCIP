///|
pub using @span {type ScipRange, type PositionEncoding, type LineIndex}

///|
pub using @scip_symbol {
  type ScipSymbol,
  type GlobalSymbol,
  type Descriptor,
  type DescriptorSuffix,
  type SymbolParseError,
  parse_symbol,
  format_symbol,
}

///|
pub using @scip_model {
  type ScipIndex,
  type Document,
  type Occurrence,
  type SymbolInfo,
  type SymbolRoles,
  type ScipCodecError,
  decode_index,
  encode_index,
}

///|
pub using @graph {type SymbolGraph, type FileId, type SymId, type DefSpan}

///|
pub using @ppr {type PprConfig, type PprQuery, type PprResult}

///|
pub using @repomap {type RepoMapConfig, type RepoMapResult}

///|
pub using @chunker {type ChunkConfig, type CodeChunk}

///|
pub using @engine {type RepoEngine, type EngineStats, type LoadStats}
