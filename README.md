# Rattle-practice

这是 `preview-1` 的 Rattle 学习仓库，当前包含一个 **Rust 方言**小程序，以及一套可实际执行的轻量 CI。

> [!IMPORTANT]
> 当前 CI 用普通 Rust 编译器 `rustc` 编译并检查程序行为，**不是 Rattle 编译器的证明检查**。通过 CI 只说明示例程序按预期运行，不代表已经完成 Rattle 形式化验证。

## 仓库内容

| 路径 | 说明 |
|---|---|
| [`src/main.rs`](src/main.rs) | 使用 `.rs` 后缀的 Rust 方言示例：读入一个 `u8`，输出整数除以 2 的结果 |
| [`.github/workflows/rattle.yml`](.github/workflows/rattle.yml) | 实际可执行的 Rust 方言冒烟测试 |
| [`Dockerfile`](Dockerfile) | 多阶段构建：`rust:1-alpine` 静态编译 → `scratch` 运行，最终镜像约 6 MB |
| [`.dockerignore`](.dockerignore) | 构建上下文排除 `.git`、CI 配置、文档、缓存与本机环境文件 |
| [`.github/workflows/docker.yml`](.github/workflows/docker.yml) | 构建 amd64/arm64 镜像并推送到 GHCR |
| [`BUILD.bazel`](BUILD.bazel) | 为将来在受支持的 Rattle 环境中构建而保留的 `rattle_binary` 目标 |
| [`MODULE.bazel`](MODULE.bazel) | 指向固定版本 Rattle 源码的 Bazel 模块覆盖配置（尚未在本仓库中完成构建验证） |

## 示例行为

```rust
fn half(even: u8) -> u8 {
    even / 2
}
```

`main` 从标准输入读取一行，用 `trim().parse::<u8>()` 解析后打印结果：

| 输入 | 输出 | 说明 |
|---|---|---|
| `8` | `half(8) = 4` | 正常路径 |
| `7` | `half(7) = 3` | 无符号整数除法向下截断，`half(7)` 不会 panic |
| `255` | `half(255) = 127` | `u8` 上限内 |
| `not-a-number`、空输入或超过 255 | panic（`unwrap()`） | Rust 方言允许 panic，只承诺内存安全 |

这份代码没有 `requires` / `ensures` 契约。它没有证明 `half` 的数学正确性，也不会在编译期拒绝奇数。未来若改写成带契约的纯 Rattle，可以尝试为 `half` 增加 `requires { even % 2 ≡ 0 }`，但那不属于当前已经验证的内容。

## 无需配置环境：用 Docker 镜像运行

镜像已发布在 GitHub Container Registry。使用者**只需要装 Docker**，不需要 Rust、Cargo 或任何编译器。

镜像为 `linux/amd64` + `linux/arm64` 双架构，Linux、macOS（含 Apple Silicon）、Windows 都直接可用。

| 项目 | 值 |
|---|---|
| 镜像 | `ghcr.io/preview-1/rattle-practice` |
| 标签 | `latest`（默认分支最新）、`vX.Y.Z`（tag）、`sha-<commit>`（可复现） |
| 基础镜像 | `scratch`（空镜像，无 shell、无包管理器） |
| 运行用户 | `65532:65532`（非 root） |
| 端口 | 无。这是一个从标准输入读一行的命令行程序，不监听端口 |
| 环境变量 | 无 |
| 数据卷 | 不需要，程序不写文件 |

### 1. 关于 GHCR 登录（当前不需要）

`ghcr.io/preview-1/rattle-practice` 目前是 **public** 包，`docker pull` 和 `docker run` 都能匿名执行，不需要登录。

只有在下面两种情况才需要登录：fork 后用自己的账号重新推送（GitHub 新建的包默认是 **private**），或者把这个包的可见性改回 private。

```bash
# 用户名填 GitHub 用户名，密码填一个带 read:packages 权限的 PAT
echo "$GHCR_TOKEN" | docker login ghcr.io -u preview-1 --password-stdin
```

只想拉取镜像的话，个人访问令牌只需要 `read:packages` 权限，不必给仓库写权限。

### 2. 拉取并运行

```bash
docker pull ghcr.io/preview-1/rattle-practice:latest

# 必须加 -i：程序从标准输入读取
printf '8\n' | docker run --rm -i ghcr.io/preview-1/rattle-practice:latest
```

输出：

```
half(8) = 4
```

其它输入：

```bash
printf '7\n'   | docker run --rm -i ghcr.io/preview-1/rattle-practice:latest   # half(7) = 3
printf '255\n' | docker run --rm -i ghcr.io/preview-1/rattle-practice:latest   # half(255) = 127
```

非法输入会让程序 panic，退出码为 `101`：

```bash
printf 'not-a-number\n' | docker run --rm -i ghcr.io/preview-1/rattle-practice:latest
echo "exit=$?"   # exit=101
```

镜像没有该程序的参数、环境变量和挂载目录，所以 `docker run` 不需要 `-e`、`-v`、`-p`。如果确实想挂载文件把输入重定向进去，可以直接用 shell 的管道，不必用 `-v`：

```bash
echo 42 > input.txt
docker run --rm -i ghcr.io/preview-1/rattle-practice:latest < input.txt   # half(42) = 21
```

### 3. 查看日志与停止容器

这是一次性批处理程序，读完一行就退出，正常用法是 `--rm` + 管道，容器会自己结束。要保留容器排查时：

```bash
# 后台运行并保留标准输入
docker run -d -i --name rattle-a ghcr.io/preview-1/rattle-practice:latest

echo 8 | docker attach rattle-a     # 送入输入，程序打印后退出

docker logs rattle-a                # 查看标准输出
docker logs -f rattle-a             # 持续跟随
docker stop rattle-a                # 停止
docker rm rattle-a                  # 删除容器
```

注意：`scratch` 镜像里没有 shell，`docker exec -it rattle-a sh` 之类命令会失败——这是刻意的，镜像只包含那一个静态二进制。

### 4. 与 Rattle-practice-2 一起运行（可选）

本仓库与 [`preview-1/Rattle-practice-2`](https://github.com/preview-1/Rattle-practice-2) 的镜像**互不依赖**，不需要容器网络，也不需要互相访问：两者都是独立的命令行程序，各自读 `stdin` 写 `stdout`。因此没有 `services` 之间的 `depends_on`，也没有共享网络或数据卷。

如果只是想把两个镜像放在一个 compose 文件里统一管理，可以这样写（保存为 `compose.yaml`）：

```yaml
services:
  rattle-a:
    image: ghcr.io/preview-1/rattle-practice:latest
    stdin_open: true
    profiles: ["tools"]

  rattle-b:
    image: ghcr.io/preview-1/rattle-practice-2:latest
    stdin_open: true
    profiles: ["tools"]
```

```bash
# -T 关闭 TTY 分配，否则管道输入会被 compose 拒绝
printf '8\n'   | docker compose run --rm -T rattle-a
printf '255\n' | docker compose run --rm -T rattle-b

docker compose logs -f        # 查看日志
docker compose down           # 停止并清理
```

`profiles` 让这两个服务不会在 `docker compose up` 时被自动拉起——它们是需要输入的一次性命令，用 `docker compose run` 调用才符合语义。

### 5. 自己构建

```bash
docker build -t rattle-practice:local .
printf '8\n' | docker run --rm -i rattle-practice:local
```

多架构构建：

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t rattle-practice:local .
```

构建分两阶段：`rust:1-alpine` 里 `apk add musl-dev` 后直接用 `rustc --edition=2021 -O -C target-feature=+crt-static` 编译出静态二进制，再 `COPY` 进 `scratch`。依赖安装层位于源码复制之前，改代码时不会重新安装依赖。

## CI 实际做什么

[工作流](.github/workflows/rattle.yml) 在 `push`、`pull_request` 和手动触发时运行一个 `ubuntu-24.04` 作业：

1. 用普通 `git` 检出当前提交，不依赖第三方 Action；
2. 用 `rustc --edition=2021 -O src/main.rs` 编译；
3. 运行程序，检查输入 `8`、`7`、`255` 的输出；并确认非法输入会触发 `unwrap()` 的 panic。

这套检查验证的是示例作为普通 Rust 程序的可编译性与可观察行为。它不运行 Bazel，不构建 Rattle，也不检查任何形式化证明。

另有 [`.github/workflows/docker.yml`](.github/workflows/docker.yml)：在 push 到 `main`、打 `v*` 标签和手动触发时，用 `docker/build-push-action` 构建 `linux/amd64` + `linux/arm64` 镜像并推送到 GHCR；`pull_request` 只构建不推送（fork 没有 `packages: write` 权限），且它只登录用于推送。登录用的是 GitHub 自动注入的 `GITHUB_TOKEN`，仓库里没有任何 PAT 或密钥。镜像推送成功后，同一作业会用 `sha-<commit>` 标签把镜像拉回来，重跑上面那三条输入断言和一条 panic 断言，确保发布的镜像与源码行为一致。

## 真正的 Rattle 验证需要什么

截至 2026-12-24，Anthropic 的 [`anthropics/rattle`](https://github.com/anthropics/rattle) 是研究预览版，**没有 GitHub Release 或可直接下载的官方编译器**。官方路径是在 x86-64 Linux 上从源码自举：官方说明约需 **12 核、32 GiB 内存、4–6 小时**，明显超出普通 GitHub 托管 runner 的适用范围。

此外：

- 不存在的 `mikamika06/rattleup@v1`、`rattle-bazel-setup` 等步骤已从工作流移除；
- 实际存在的 [`rattlelang/rattleup`](https://github.com/rattlelang/rattleup) 是社区预览工具，仅在 Apple Silicon macOS 上安装 AnTT 证明检查器，不安装 Rattle 编译器，也不是 GitHub Action；
- 本仓库保留的 Bazel 文件面向配置好的重型本地或自托管环境，当前 CI 不声称它们构建成功。

想学习 Rattle 的语法与证明，请先阅读上游的 [Rattle 指南](https://github.com/anthropics/rattle/blob/main/rattle/docs/GUIDE.md) 和 [AnTT 入门](https://github.com/anthropics/rattle/blob/main/antt/docs/primer.md)。
