# 维护步骤

1. 阅读 README 和 context_map，确认目标与限制。
2. 修改 Sources 或 Assets。应用图标背景须铺满 1024 × 1024 画布，保持完全不透明。
3. 运行 `bash Tests/run.sh`，检查会话恢复和连续点击处理。
4. 修改 VERSION，运行 `bash package.sh`，核对二进制包含 arm64 和 x86_64。
5. 检查应用签名、ZIP 校验值、图标资源和文档中的文件名一致。
6. 提交 Git 并推送，回读远端提交。其他 Mac 直接下载 dist 中的最新 ZIP。

当前远端为 `https://github.com/sxtnxy/awake-eight.git`，按用户选择保持 Public。主分支为 main。

安装更新时先确认实际运行路径。已有 App 使用 Bundle ID `local.awake-eight.menubar`；替换完整应用包并保留备份，避免旧图标文件残留导致签名失败。重新启动后回读版本和路径。

运行状态位于当前账号的 `~/Library/Application Support/AwakeEight`，保留在各电脑本地。原偏好设置恢复记录和 session.lock 不提交到仓库。
