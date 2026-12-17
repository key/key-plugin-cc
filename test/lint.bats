#!/usr/bin/env bats
# lint プラグイン共通の「担当外なら何もしない」挙動を検証する。
# 外部リンタ（rumdl/ruff/...）に依存しない分岐だけをテストするので、
# CI にリンタ本体が無くても決定的に通る。

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test "lint scripts skip unrelated extensions without output" {
  for p in lint-markdown lint-python lint-shell lint-yaml lint-toml lint-c; do
    run bash "$REPO_ROOT/plugins/$p/hooks/scripts/lint.sh" <<< '{"tool_input":{"file_path":"/tmp/foo.bin"}}'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
  done
}

@test "lint-markdown skips when file_path is empty" {
  run bash "$REPO_ROOT/plugins/lint-markdown/hooks/scripts/lint.sh" <<< '{"tool_input":{"file_path":""}}'
  [ "$status" -eq 0 ]
}

@test "lint-markdown skips a .md file when CLAUDE_PROJECT_DIR is unset" {
  run env -u CLAUDE_PROJECT_DIR bash "$REPO_ROOT/plugins/lint-markdown/hooks/scripts/lint.sh" <<< '{"tool_input":{"file_path":"/tmp/x.md"}}'
  [ "$status" -eq 0 ]
}

@test "lint-c skips a .c file when the project has no .clang-format" {
  tmp="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$tmp"
  echo 'int main(void){return 0;}' > "$tmp/x.c"
  run env CLAUDE_PROJECT_DIR="$tmp" bash "$REPO_ROOT/plugins/lint-c/hooks/scripts/lint.sh" \
    <<< "{\"tool_input\":{\"file_path\":\"$tmp/x.c\"}}"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

# ── lint-yaml: ryl / yamllint の選択 ─────────────────────────────────────
# 引数を記録し、指定の終了コードを返すスタブを PATH の先頭に置く。
# $1=名前, $2=終了コード
stub() {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/usr/bin/env bash\necho "$@" >> "%s"\necho "%s-finding"\nexit %s\n' \
    "$BATS_TEST_TMPDIR/$1.args" "$1" "$2" > "$BATS_TEST_TMPDIR/bin/$1"
  chmod +x "$BATS_TEST_TMPDIR/bin/$1"
}

# プロジェクト内の YAML を編集したイベントを lint-yaml に流す
lint_yaml() {
  proj="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$proj"
  echo 'a: 1' > "$proj/x.yml"
  run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" CLAUDE_PROJECT_DIR="$proj" \
    bash "$REPO_ROOT/plugins/lint-yaml/hooks/scripts/lint.sh" \
    <<< "{\"tool_input\":{\"file_path\":\"$proj/x.yml\"}}"
}

@test "lint-yaml runs ryl through its check subcommand" {
  stub ryl 0
  stub yamllint 0
  lint_yaml
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/ryl.args")" = "check $BATS_TEST_TMPDIR/proj/x.yml" ]
  [ ! -e "$BATS_TEST_TMPDIR/yamllint.args" ]
}

@test "lint-yaml blocks on ryl findings" {
  stub ryl 1
  stub yamllint 0
  lint_yaml
  [ "$status" -eq 2 ]
  [[ "$output" == *"ryl-finding"* ]]
  [ ! -e "$BATS_TEST_TMPDIR/yamllint.args" ]
}

@test "lint-yaml falls back to yamllint when ryl cannot run" {
  stub ryl 2
  stub yamllint 1
  lint_yaml
  [ "$status" -eq 2 ]
  [[ "$output" == *"yamllint-finding"* ]]
  [[ "$output" != *"ryl-finding"* ]]
}
