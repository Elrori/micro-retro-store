# MicroRetro 应用商店

[商店网页](https://micro-retro-web.pages.dev) · [EdgeOne 目录](https://micro-retro-store.edgeone.run/index.json) · [Cloudflare 目录](https://micro-retro-store.pages.dev/index.json)

推送 main 或手动运行 Publish MicroRetro Store 会生成完整应用目录、图标和 MRA 安装包，先发布到 Cloudflare Pages，校验通过后再将同一份产物发布到腾讯云 EdgeOne Pages。两个平台的项目名均为 micro-retro-store。商店仓库还需设置 Actions Secret `EDGEONE_API_TOKEN`。固件仓库单独发布网页，商店发布无需访问私有仓库。两个项目各自配置 Actions Secrets 中的 CLOUDFLARE_ACCOUNT_ID 和 CLOUDFLARE_API_TOKEN（目标账户 Cloudflare Pages 编辑权限）。

## 添加应用

1. 在 lua-app/<id>/ 放置 main.lua、正方形 icon.png、meta.json，资源和模块分别放入 assets/、lib/。应用私有配置用 storage 接口。
2. 参考现有 meta.json，目录与 id 一致。填写 title、category、desc、screen 和递增的正整数 version。保留原 ID 和存档键名。应用如需额外的 DevKit 模块请放入自己的 lib/。
3. 安装 Python 3.12 和 Pillow 11.3.0，在仓库根运行以下命令。请使用空的输出目录。

```sh
python tools/build_store.py
python tools/check_store.py out/pages
```

发布前后分别校验本地产物和线上内容。下载路径保持为 /<id>.mra。index.json 提供网页数据，index.txt 兼容旧系统，catalog.mrc 包含 MRS1 头、制表符分隔的元数据与 36×36 MA08 图标。最多 64 项。删除应用后重新发布，已安装的应用不受影响。

打包工具使用 MicroRetro DevKit 的应用打包代码和通用主题模块。public/ 仅保存商店配置、兼容跳转和响应头，网页源码位于固件仓库。

## 发布安全

只有本仓库 main 分支的推送和手动运行会发布。构建任务不引用部署密钥。发布任务使用新的运行环境，只下载本次构建的静态产物，不检出仓库或运行仓库脚本。两个上传步骤分别接收各自平台的令牌。部署后逐个下载目录、安装包和图标，与本次构建逐字节比对。EdgeOne 默认域名若返回 HTTP 401，工作流会警告并跳过该站的文件比对，发布成功也不能说明设备可下载。绑定公开域名后，将 Actions 变量 `EDGEONE_STORE_ORIGIN` 设为该域名的 HTTPS 地址（不带路径），即可强制校验该站，任何下载或内容错误都会使工作流失败。`store.cfg` 仍指向 Cloudflare，测试 EdgeOne 请直接访问 `https://micro-retro-store.edgeone.run/catalog.mrc` 和 `/<id>.mra`。

请用独立的 Pages 编辑令牌，限制到目标账户。对外部贡献使用拉取请求，合并前检查工作流、打包脚本、应用权限和跳转规则。建议为 main 启用分支保护，并限制能修改工作流的人员。工作流本身的变更仍可能影响密钥，不能用任务隔离替代代码审核。
