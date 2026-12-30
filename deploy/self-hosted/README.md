# Readest 自建部署与客户端打包指南（极简 Fork 版）

本目录提供与上游 `docker/compose.yaml` 解耦的单域名 HTTPS 自建部署套件（内置 Caddy 自动签发证书），不修改上游 Docker 编排文件，方便后续无冲突同步 `readest/readest` 更新。

## 1. VPS 一键部署后端

前置条件：一台公网 Linux VPS（已安装 Docker + Compose 插件，开放 `80`/`443` 端口），并将你的域名（如 `readest.example.com`）A/AAAA 记录解析到该 VPS。

```bash
git clone https://github.com/tuoni7803-ai/readest.git
cd readest

# 1) 一键生成高强度密码、JWT_SECRET、HS256 ANON_KEY / SERVICE_ROLE_KEY 和 docker/.env
chmod +x deploy/self-hosted/init-env.sh
./deploy/self-hosted/init-env.sh readest.example.com

# 2) 启动整套后端（Postgres + Auth + PostgREST + MinIO + Readest Web + Caddy）
docker compose --env-file docker/.env \
  -f docker/compose.yaml \
  -f deploy/self-hosted/compose.caddy.yaml \
  up -d
```

打开 `https://readest.example.com` 注册你自己的账号（默认免 SMTP 自动确认）。

### 注册完账号后立即关闭公开注册（强烈建议）

编辑 `docker/.env`，将 `DISABLE_SIGNUP=false` 改为 `DISABLE_SIGNUP=true`，然后重载 `auth` 容器：

```bash
docker compose --env-file docker/.env \
  -f docker/compose.yaml \
  -f deploy/self-hosted/compose.caddy.yaml \
  up -d auth
```

## 2. 使用 GitHub Actions 打包客户端（Windows / macOS / Android FOSS）

在 GitHub 仓库 **Settings → Secrets and variables → Actions** 中添加 3 个 Secrets（值在运行 `init-env.sh` 时已打印）：

| Secret 名称 | 示例值 | 说明 |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `https://readest.example.com` | 自建后端域名 |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | `eyJhbGci...` | `docker/.env` 里的 `ANON_KEY` |
| `NEXT_PUBLIC_API_BASE_URL` | `https://readest.example.com` | 自建后端域名 |

> **可选 Android 持久化签名**：如果不配签名 Secret，Workflow 会自动生成临时自签名证书打包 APK（可直接安装，但下次升级需卸载重装）。若希望后续覆盖升级，生成一次 keystore 后配置 `ANDROID_KEY_BASE64`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。

配置完成后，进入 **Actions → Build Self-Hosted Clients → Run workflow**，勾选需要构建的平台（Windows / macOS / Android FOSS）并填写发布标签（如 `selfhosted-v1`），构建完成后安装包会自动上传到 **GitHub Releases**。

## 3. 日常同步上游更新 & 升级 VPS

```bash
# 在本地或服务器同步上游（极简补丁仅改动 2 个前端文件，几乎无冲突）
git remote add upstream https://github.com/readest/readest.git 2>/dev/null || true
git fetch upstream
git merge upstream/main
git push origin main

# 等 GitHub Actions 自动推完新镜像后，在 VPS 上执行升级：
git pull
docker compose --env-file docker/.env -f docker/compose.yaml -f deploy/self-hosted/compose.caddy.yaml pull
docker compose --env-file docker/.env -f docker/compose.yaml -f deploy/self-hosted/compose.caddy.yaml up -d --wait db
docker compose --env-file docker/.env -f docker/compose.yaml -f deploy/self-hosted/compose.caddy.yaml exec db /docker-entrypoint-initdb.d/zz-readest-migrations.sh
docker compose --env-file docker/.env -f docker/compose.yaml -f deploy/self-hosted/compose.caddy.yaml up -d
```
