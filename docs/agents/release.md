# 发行操作手册（release）

> 版本发行（git tag + 发行包）的操作步骤与口径。签名材料防护见 docs/SECURITY.md；提交规范见 docs/agents/git-committing.md。

## 一、前置检查

- 工作区干净：`git status` 无未提交改动（含 spec 工件），活跃 spec 轮次已完结
- 版本号已提升：`AppScope/app.json5` 的 `versionName`/`versionCode`（先例：轮次提交中一并提升，如 0.8.0/8000）
- master 与远端同步：`git status` 确认无领先/落后

## 二、构建发行包

```
devecocli build --build-mode release
```

- 构建产出两包：`entry/build/default/outputs/default/` 下 `entry-default-signed.hap`（本机调试签名经 `signing.local.json5` 注入，仅本机设备可装）与 `entry-default-unsigned.hap`（无签名）
- 发行用无签名包：以「应用名+版本号」命名复制到项目上级目录，如 `Copy-Item entry\build\default\outputs\default\entry-default-unsigned.hap ..\BiliRadio-vX.Y.Z.hap`
- 产物新鲜度核对：`unsigned.hap` 时间戳须不早于最后代码提交（工作区未提交改动已编入产物时以改动内容为准）
- debug 与 release 的差异仅在编译优化与签名：ArkTS 无条件编译，应用内「调试模式」是运行时开关且默认关闭，应用日志（内存缓冲 + 沙箱落盘）为常开功能，release 包不做剔除
- 混淆未开启（`entry/build-profile.json5` obfuscation `enable: false`）

## 三、发行说明口径

- 概况式平实条目：直接陈述做了什么，一句话一条；不逐条罗列细节（git 历史承载），不用评价式标题（如「更好用」）
- 面向一般用户：不写组件/文件/机制术语；本轮新功能开发中修正的缺陷不单列（属开发过程，不算修复），既有 bug 修复以「修复……的问题」句式并入
- 纯 docs/chore 提交不进发行说明

## 四、打 tag 并推送

沿用先例（v0.5.0/v0.6.0/v0.7.0）：lightweight tag，打在发行时点的 HEAD：

```
git tag vX.Y.Z
git push origin vX.Y.Z
```

## 五、撤销发行

发行后发现须追加功能时：

```
git push origin --delete vX.Y.Z
git tag -d vX.Y.Z
```

master 提交历史不动，追加功能完成后再按上述流程重新发行。
