#!/usr/bin/env bash
# MIT 6.858 实验仓库管理示例。Bash 4 / 旧版 Git：使用 checkout，不使用 git -C/switch。
# 默认仓库结构：/home/httpd/.git、/home/httpd/lab/、/home/httpd/reset-grades.sh
# 建议把本脚本放在仓库之外，例如 /tmp/lab-manager.sh。
# 不自动 stash、reset、clean、push，不停止服务；运行前自行停止实验服务。
set -euo pipefail

REPO_URL="${LAB_REPO_URL:-https://github.com/wwwjyyy/nnis-lab.git}"
REPO_DIR="${LAB_REPO_DIR:-/home/httpd}"
EXPECTED_USER="${LAB_EXPECTED_USER:-httpd}"
TEMP_DIR=""

die() { printf '错误：%s\n' "$*" >&2; exit 1; }
cleanup() {
    if [ -n "$TEMP_DIR" ] && [ -d "$TEMP_DIR" ]; then
        rm -rf -- "$TEMP_DIR"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'printf "执行失败（第 %s 行），已停止。请先检查当前状态。\n" "$LINENO" >&2' ERR

usage() {
    cat <<'EOF'
用法：bash lab-manager.sh [实验编号] [操作]
      bash lab-manager.sh status

实验编号：1、2、3、4（对应远程 lab1～lab4；分支必须存在）
操作：
  prepare       首次部署或更新，然后 make（默认）
  update        首次部署或更新，不编译
  build         只编译当前实验，不联网、不切换分支
  reset-grades  确认后运行已有 reset-grades.sh；不联网、不切换分支
  status        查看当前分支及实验改动

无参数时交互读取。例：bash lab-manager.sh 1 prepare
环境变量（可选）：LAB_REPO_URL、LAB_REPO_DIR、LAB_EXPECTED_USER。
此示例不提供丢弃本地代码的 reset，也不自动删除编译产物。
EOF
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
esac
[ "$#" -le 2 ] || die "参数过多；使用 --help 查看用法。"

lab_number="${1:-}"
action="${2:-}"
if [ "$lab_number" = status ]; then
    [ "$#" -eq 1 ] || die "status 不需要其他参数。"
    action=status
else
    if [ -z "$lab_number" ]; then
        [ -t 0 ] || die "非交互运行必须指定实验编号。"
        read -r -p '实验编号 [1-4]：' lab_number
        read -r -p '操作 [prepare/update/build/reset-grades/status，默认 prepare]：' action
    fi
    case "$lab_number" in 1|2|3|4) ;; *) die "实验编号必须为 1～4。" ;; esac
    action="${action:-prepare}"
fi
case "$action" in prepare|update|build|reset-grades|status) ;; *) die "未知操作：$action" ;; esac

for tool in git mktemp cp awk find; do
    command -v "$tool" >/dev/null 2>&1 || die "缺少命令：$tool"
done
[ "$(id -un)" = "$EXPECTED_USER" ] || die "请以 $EXPECTED_USER 用户运行；不要使用 sudo 执行整个脚本。"
[ -d "$REPO_DIR" ] || die "目标目录不存在：$REPO_DIR"
REPO_DIR="$(cd "$REPO_DIR" && pwd -P)"
[ "$REPO_DIR" != / ] || die "目标目录不能是 /。"
[ -w "$REPO_DIR" ] || die "目标目录不可写。"
LAB_DIR="$REPO_DIR/lab"

# 子 shell 中 cd，不改变调用函数的工作目录。
repo_git() { (cd "$REPO_DIR" && git "$@"); }
current_branch() { repo_git symbolic-ref --quiet --short HEAD; }

check_repo() {
    [ -d "$REPO_DIR/.git" ] && [ ! -L "$REPO_DIR/.git" ] ||
        die "目标目录没有普通 .git 目录；此示例不处理 worktree 或符号链接 .git。"
    local top origin
    top="$(repo_git rev-parse --show-toplevel)"
    [ "$(cd "$top" && pwd -P)" = "$REPO_DIR" ] || die "仓库根目录不匹配。"
    origin="$(repo_git config --get remote.origin.url)" || die "缺少 origin。"
    [ "$origin" = "$REPO_URL" ] || die "origin 与配置不符：$origin（如使用 SSH 地址，请修改配置）。"
}

# 主目录作为仓库根目录时，限制仓库允许写入的顶层路径。
# 若以后增加目录，请在审阅内容后扩展白名单。
validate_tree() {
    local root="$1" ref="$2" names name
    names="$(cd "$root" && git ls-tree --name-only "$ref")"
    while IFS= read -r name; do
        case "$name" in
            lab|reset-grades.sh|README|README.md|LICENSE|LICENSE.md|.gitignore|.gitattributes) ;;
            *) die "仓库含未批准的顶层路径：$name；请先检查并修改白名单。" ;;
        esac
    done <<< "$names"
    if (cd "$root" && git ls-tree -r "$ref") | awk '$1 == "160000" {found=1} END {exit !found}'; then
        die "仓库包含嵌套仓库引用（gitlink）；请先处理子模块，不能把空 lab 当作部署成功。"
    fi
    [ "$(cd "$root" && git ls-tree "$ref" -- lab | awk '{print $1}')" = 040000 ] ||
        die "lab 必须是普通目录。"
    case "$(cd "$root" && git ls-tree "$ref" -- lab/Makefile | awk '{print $1}')" in
        100644|100755) ;;
        *) die "所选版本缺少普通文件 lab/Makefile；请检查仓库内容。" ;;
    esac
}

check_clean() {
    local pending marker
    for marker in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge; do
        [ ! -e "$REPO_DIR/.git/$marker" ] || die "存在未结束的 Git 操作：$marker"
    done
    # 所有已跟踪文件都检查；未跟踪文件只检查实验目录和成绩脚本。
    repo_git diff --quiet --ignore-submodules=none || die "有未暂存修改，请先自行提交或备份。"
    repo_git diff --cached --quiet --ignore-submodules=none || die "有已暂存修改，请先自行提交或备份。"
    pending="$(repo_git ls-files --others --exclude-standard -- lab reset-grades.sh)"
    [ -z "$pending" ] || die "实验中有未跟踪文件，请先备份、提交或配置忽略规则：
$pending"
}

deploy_or_update() {
    local branch="lab$lab_number" entry old
    if [ ! -e "$REPO_DIR/.git" ] && [ ! -L "$REPO_DIR/.git" ]; then
        TEMP_DIR="$(mktemp -d)"
        git clone -b "$branch" -- "$REPO_URL" "$TEMP_DIR/repo"
        validate_tree "$TEMP_DIR/repo" HEAD
        # 完整检查所有顶层冲突，再开始复制；不覆盖现有 lab 或脚本。
        shopt -s dotglob nullglob
        for entry in "$TEMP_DIR/repo/"*; do
            [ ! -e "$REPO_DIR/${entry##*/}" ] && [ ! -L "$REPO_DIR/${entry##*/}" ] ||
                die "首次部署遇到已有路径：$REPO_DIR/${entry##*/}；请先移走或备份。"
        done
        for entry in "$TEMP_DIR/repo/"*; do
            cp -a -- "$entry" "$REPO_DIR/"
        done
        shopt -u dotglob nullglob
        # 仅本地忽略，不写入项目 .gitignore。
        cat >> "$REPO_DIR/.git/info/exclude" <<'EOF'
/.bash_logout
/.bashrc
/.cache/
/.gdbinit
/.profile
/.ssh/
/.sudo_as_admin_successful
EOF
        check_repo
    else
        check_repo
        check_clean
        old="$(current_branch)" || die "当前为 detached HEAD，请先切回本地分支。"
        # 固定 refspec：即使之前只克隆过一个分支，也能获取其他 lab 分支。
        repo_git fetch origin '+refs/heads/*:refs/remotes/origin/*'
        repo_git show-ref --verify --quiet "refs/remotes/origin/$branch" || die "远程不存在 $branch。"
        validate_tree "$REPO_DIR" "refs/remotes/origin/$branch"
        if repo_git show-ref --verify --quiet "refs/heads/$branch"; then
            repo_git merge-base --is-ancestor "refs/heads/$branch" "refs/remotes/origin/$branch" ||
                die "$branch 含远程没有的本地提交或已经分叉；请自行处理，脚本不覆盖历史。"
        fi
        if [ "$old" != "$branch" ]; then
            # 被忽略的编译产物也会跨分支残留，所以切换前检查它们。
            [ -z "$(repo_git ls-files --others -- lab)" ] ||
                die "切换实验前请先备份或清理 lab 内未跟踪文件（包括被忽略的构建产物）。"
            if repo_git show-ref --verify --quiet "refs/heads/$branch"; then
                repo_git checkout "$branch"
            else
                repo_git checkout -b "$branch" --track "origin/$branch"
            fi
        fi
        # 等价于 fetch 后只允许快进的更新；明确使用刚刚获取的目标。
        repo_git merge --ff-only "refs/remotes/origin/$branch"
    fi
    printf '已就绪：%s，提交 %s\n' "$branch" "$(repo_git rev-parse --short HEAD)"
}

require_selected_lab() {
    check_repo
    [ "$(current_branch)" = "lab$lab_number" ] || die "当前不是 lab$lab_number；请先执行对应 update。"
    validate_tree "$REPO_DIR" HEAD
    [ -d "$LAB_DIR" ] && [ ! -L "$LAB_DIR" ] || die "实验目录不存在或是符号链接。"
}

build_lab() {
    require_selected_lab
    command -v make >/dev/null 2>&1 || die "缺少 make。"
    [ -f "$LAB_DIR/Makefile" ] && [ ! -L "$LAB_DIR/Makefile" ] || die "工作区缺少普通 Makefile。"
    case "$lab_number" in
        1) (cd "$LAB_DIR" && make) ;;
        2) (cd "$LAB_DIR" && make) ;;
        3) (cd "$LAB_DIR" && make) ;;
        4) (cd "$LAB_DIR" && make) ;;
    esac
    # 各实验的额外初始化可加在上方对应 case 中；此处不猜测命令。
}

case "$action" in
    status)
        check_repo
        repo_git status --short --branch -- lab reset-grades.sh
        printf '仓库：%s\n实验目录：%s\n' "$REPO_DIR" "$LAB_DIR"
        ;;
    prepare) deploy_or_update; build_lab ;;
    update) deploy_or_update ;;
    build) build_lab ;;
    reset-grades)
        require_selected_lab
        [ -f "$REPO_DIR/reset-grades.sh" ] && [ ! -L "$REPO_DIR/reset-grades.sh" ] || die "缺少普通 reset-grades.sh 文件。"
        [ -t 0 ] || die "reset-grades 需要交互确认。"
        printf '将从 %s 运行 bash ./reset-grades.sh（不带参数）。\n' "$REPO_DIR"
        printf '此操作的具体修改取决于你已有的脚本，请先确认它适用于当前实验。\n'
        read -r -p '输入 YES 继续：' answer
        [ "$answer" = YES ] || die "已取消。"
        (cd "$REPO_DIR" && bash ./reset-grades.sh)
        ;;
esac
