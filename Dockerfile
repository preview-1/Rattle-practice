# syntax=docker/dockerfile:1

# 构建阶段：Alpine + 官方 Rust 工具链，产出静态链接的 musl 二进制
FROM rust:1-alpine AS build

# musl-dev 提供 crt 与链接器所需的静态库；安装放在复制源码之前，便于层缓存
RUN apk add --no-cache musl-dev

WORKDIR /src

# 先只复制源码目录，源码不变时下面的 rustc 层可命中缓存
COPY src ./src

# std-only 程序，不依赖 Cargo，直接调用 rustc；-C target-feature=+crt-static 显式要求静态链接
RUN rustc --edition=2021 -O -C target-feature=+crt-static src/main.rs -o half

# 运行阶段：scratch（空镜像），只有这一个静态二进制
FROM scratch

COPY --from=build /src/half /usr/local/bin/half

# 用数字 UID/GID 指定非 root 用户；scratch 里没有 /etc/passwd，因此不能用用户名
USER 65532:65532

ENTRYPOINT ["/usr/local/bin/half"]
