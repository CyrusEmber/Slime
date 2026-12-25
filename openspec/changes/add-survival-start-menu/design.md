## Decisions
本次三档设计取代原生存手记的单档约定。第一档继续使用原文件名，旧记录缺失的世界状态使用初始值，首次保存时升级。

沿用单岛运行入口，不新增场景。游戏开始前暂停模拟并显示主菜单。新开和选档明确指向档位，继续选择保存时间最新的有效记录。覆盖已有进度需要确认。通过 F9 保存返回菜单后，在重新生成的岛上恢复所选记录，杜绝跨档污染。

## Ownership and interfaces
- Start menu owns navigation, keyboard focus, bilingual summaries and local display of settings. Language, game volume and camera sensitivity apply across saves.
- Journal owns the active slot, play time, autosaving and save-before-return. Slot 1 keeps the old filename. Each slot validates its own data and backup.
- The existing snapshot owns actor, colony and technology state. A world snapshot owns stable settlement IDs, visits, resource references, compact harvest data and guard progress. Weather reuses the simulation's own state and schedule. Validate before applying any part of a save.
- Ignore destruction, including walls, burnt vegetation and terrain changes. No offline simulation or mid-animation resume.
