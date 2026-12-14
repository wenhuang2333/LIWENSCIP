///|
#derive(Eq, @debug.Debug)
pub(all) struct ChunkConfig {
  max_chunk_tokens : Int32
  min_chunk_tokens : Int32
  overlap_lines : Int32
  inject_context_header : Bool
}

///|
pub fn ChunkConfig::default() -> ChunkConfig {
  {
    max_chunk_tokens: 512,
    min_chunk_tokens: 128,
    overlap_lines: 4,
    inject_context_header: true,
  }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct CodeChunk {
  chunk_id : String
  file_path : String
  language : String
  start_line : Int32
  end_line : Int32
  enclosing_symbols : Array[String]
  defined_symbols : Array[String]
  referenced_symbols : Array[String]
  context_header : String
  content : String
  token_count : Int32
}
