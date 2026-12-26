# MicroRetro 应用商店

应用源码位于 lua-app/<应用 ID>/，每个应用提供 main.lua、meta.json 和 icon.png。更新时增加 version，保留 id 和用户存档键名。category 为分类，desc 为详情简介。

网页和打包工具由 esp32-micro-retro 仓库维护。Cloudflare Pages 从固件仓库构建，读取本仓库 main 分支的应用。此仓库不保存设备配置、令牌或用户数据。
