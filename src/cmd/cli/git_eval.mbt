///|
fn is_eval_source_file(path : String) -> Bool {
  (
    path.has_suffix(".mbt") ||
    path.has_suffix(".ts") ||
    path.has_suffix(".rs") ||
    path.has_suffix(".py")
  ) &&
  !path.has_suffix(".mbti") &&
  !path.has_suffix("_test.mbt") &&
  !path.has_suffix("_wbtest.mbt")
}

///|
/// Extract multi-file LOFO evaluation samples from real Git commit history.
pub async fn extract_git_eval_samples(
  repo_dir : String,
  eng : @engine.RepoEngine,
  max_commits : Int32,
) -> (Array[@eval.EvalSample], Int32) {
  let active_set : Map[String, Bool] = Map([])
  for p in eng.file_paths() {
    active_set[p] = true
  }
  let scan_limit = (max_commits * 5).to_string()
  let res = @process.run(
    "git",
    [
      "-C", repo_dir, "log", "--no-merges", "--name-only", "--pretty=format:__COMMIT__%H",
      "-n", scan_limit,
    ],
    stdout=Collect,
    stderr=Discard,
  ) catch {
    _ => return ([], 0)
  }
  if res.exit_code != 0 {
    return ([], 0)
  }
  let text = res.stdout_text() catch { _ => return ([], 0) }

  let samples : Array[@eval.EvalSample] = []
  let mut cur_sha = ""
  let mut cur_files : Array[String] = []
  let mut scanned_commits = 0
  let mut qualifying_commits = 0

  let flush_commit = fn() {
    if cur_sha.is_empty() || qualifying_commits >= max_commits {
      return
    }
    let valid : Array[String] = []
    for f in cur_files {
      if is_eval_source_file(f) && active_set.contains(f) {
        valid.push(f)
      }
    }
    if valid.length() >= 2 && valid.length() <= 12 {
      qualifying_commits += 1
      for i = 0; i < valid.length(); i = i + 1 {
        let seed = valid[i]
        let targets : Array[String] = []
        for j = 0; j < valid.length(); j = j + 1 {
          if i != j {
            targets.push(valid[j])
          }
        }
        samples.push({
          commit_sha: cur_sha,
          seed_file: seed,
          target_files: targets,
        })
      }
    }
  }

  for raw_line in text.split("\n") {
    let line = raw_line.trim().to_owned()
    if line.is_empty() {
      continue
    }
    if line.has_prefix("__COMMIT__") {
      flush_commit()
      if qualifying_commits >= max_commits {
        break
      }
      cur_sha = line.clamped_view(start=10, end=line.length()).to_owned()
      cur_files = []
      scanned_commits += 1
    } else {
      cur_files.push(line)
    }
  }
  flush_commit()
  ignore(scanned_commits)
  (samples, qualifying_commits)
}

///|
pub fn format_eval_markdown(
  repo_dir : String,
  commits : Int32,
  queries : Int32,
  rows : Array[@eval.EvalRow],
) -> String {
  let buf = StringBuilder()
  buf.write_string("## liwenscip Recall@Budget Offline Benchmark Report\n")
  buf.write_string("- Repo: `" + repo_dir + "`\n")
  buf.write_string(
    "- Qualifying Multi-File Commits: " +
    commits.to_string() +
    " (Total LOFO Queries: " +
    queries.to_string() +
    ")\n\n",
  )
  buf.write_string(
    "| Budget | Method | Recall@B | HitRate@B | MRR@B | NDCG@B | Avg Utilization |\n",
  )
  buf.write_string("| ---: | :--- | ---: | ---: | ---: | ---: | ---: |\n")
  for r in rows {
    let pct = fn(x : Double) -> String {
      let v = (x * 1000.0).to_int().to_double() / 10.0
      v.to_string() + "%"
    }
    let f3 = fn(x : Double) -> String {
      let v = (x * 1000.0).to_int().to_double() / 1000.0
      v.to_string()
    }
    buf.write_string(
      "| " +
      r.budget.to_string() +
      " | " +
      r.method_name +
      " | " +
      pct(r.recall) +
      " | " +
      pct(r.hit_rate) +
      " | " +
      f3(r.mrr) +
      " | " +
      f3(r.ndcg) +
      " | " +
      pct(r.avg_utilization) +
      " |\n",
    )
  }
  buf.to_string()
}
