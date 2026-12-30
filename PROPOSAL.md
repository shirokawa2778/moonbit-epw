# moonbit-epw 项目申报书

## 基本信息
- 项目名称：`moonbit-epw`（`shirokawa2778/epw@0.2.2`）——纯 MoonBit 1.0 EnergyPlus Weather（`.epw`）全标准气象编解码、太阳辐照与湿空气物理分析及离线可视化基础库
- 参赛者：`shirokawa2778`
- 联系方式：`1502645009@qq.com`
- GitHub 仓库链接：https://github.com/shirokawa2778/moonbit-epw （连续分阶段有效 commits，持续通过 GitHub Actions CI）
- Mooncakes 包地址：https://mooncakes.io/docs/shirokawa2778/epw （`shirokawa2778/epw`）
- 项目方向：MoonBit 科学计算基础库 / 建筑能耗仿真、新能源评估与工业气象数据基础设施
- 是否为移植项目：否（基于美国能源部 DOE EnergyPlus `.epw` 公开规范及公开物理方程的 Clean-Room 纯 MoonBit 1.0 实现）

## 项目简介
`moonbit-epw` 面向需要在 MoonBit、WebAssembly（Wasm-GC）浏览器应用或 CLI 数据流水线中处理建筑能耗与新能源气象数据的开发者，提供完整符合 U.S. DOE EnergyPlus Weather（`.epw`）规范的基础库。项目零第三方运行时依赖（仅依赖 `moonbitlang/core`）、零 C FFI，提供强类型 `EpwDocument` 模型、UTF-8/UTF-16 BOM 严格编解码、全纬太阳几何与倾斜面 POA 辐照转换、ASHRAE 湿空气物性与质量审计、暖通设计日/度日/焓负荷/风能密度分析、标准化 CSV 导出及离线 SVG/HTML5 可视化，并在 `js`、`wasm-gc`、`native` 三后端保证 SHA-256 逐字节一致。

## 通用性说明与生态对比
- **广谱可复用原语**：`.epw` 是 EnergyPlus、OpenStudio、Radiance、Ladybug Tools 与光伏发电建模通用的 8,760h 气象交换格式。本项目不仅解析文件，还提供可独立复用的 ENU 太阳方位角/天顶角、Hay-Davies 与 Liu-Jordan 倾斜面 POA 辐照、ASHRAE 湿球/焓值/比容/空气密度求解器、物理质量审计证书、快照差分门禁与离线图表引擎，可供浏览器 Wasm-GC 工具、批处理 CLI、CI 门禁与下游能源库直接复用。
- **生态查重与相邻包衔接（2026-12-30）**：检索本地 `mooncakes.io` 全量 5,035 包及 GitHub `language:MoonBit`（关键词 `epw, energyplus, tmy, tmy3, hdd, cdd, psychrometric, ashrae, hvac`），除本包外无其他 `.epw`/TMY 建筑气象库。与生态相邻包分工明确且可直接衔接：`jiujitong/solar-sim@0.3.0` 专注光伏组件 I-V 仿真，本库可为其提供经辐射闭合与 $k_t$ 审计的逐时/POA 辐照与干球输入；`STW135-2026/moonpv@0.3.1` 面向 SunSpec 逆变器；`SupremeHuaji/MoonMet@0.1.0` 面向大气气块/CAPE 动力气象；`jiujitong/skycal@0.1.0` 专注天文历算；`jshsj124/moonaerowx@0.1.0` 面向航空 METAR/TAF 电报。

## 预期使用场景
1. **浏览器 Wasm-GC 建筑暖通与光伏倾斜面评估**：无需安装桌面 EnergyPlus，直接对 8,760h `.epw`（如 `examples/temperate_tmy.epw`）调用 `compute_hdd_cdd`、`compute_enthalpy_load_hours`、`compute_design_days`、`compute_tilted_solar_summary`、`compute_wind_power_density` 与 `render_climate_html`（或 CLI `poa`/`design-days`/`wind-power`/`render-html`）。单年全链路在 Wasm-GC 下约 `84.8 ms`，Boulder 站 40° 朝南 POA `2188.90 kWh/m²`（较水平 GHI 增益 `+18.39%`）、`HDD = 3056.95`、`0.4%` 制冷 `33.0 °C / MCWB 23.31 °C`，输出 `30,274 B` 双 SVG 离线报告与 21 列分析 CSV。
2. **气象数据湖 CI 质检与未来情景回归门禁**：数据工程团队通过 `node tools/epw.cjs audit` 自动拦截损坏 `.epw`（UTF-16 畸形字节、$k_t > 1.2$ 超大气层外毛刺、辐射闭合失配、单通道缺失掩盖的夜间正辐射、$T_{dp} > T_{db}$ 与高缺失率），`examples/defective_audit.epw` 以退出码 `3` 拦截全部 6 类违规；`diff --max-temp-delta 0.5` 对比 `examples/temperate_tmy.epw` 与 `examples/temperate_future_2050.epw` 量化 `+2.50 °C` 增温与负荷漂移。
3. **下游 MoonBit 能源/数据应用基础依赖库**：其他 MoonBit 工具或光伏库（如 `jiujitong/solar-sim@0.3.0`）直接引入 `shirokawa2778/epw`，调用 `parse_epw_bytes`、`audit_epw`、`compute_poa_irradiance` 与 `export_hourly_csv` 消费经物理认证的气象流；隔离消费包 `examples/public_consumer/` 已验证三后端 EPW 与 CSV 输出 SHA-256 逐字节一致。

## 核心功能范围
- 全 8 行 EPW 文件头与 35 列逐时记录无损编解码（`parse_epw` / `serialize_epw`），兼容官方旧版 IWEC/TMY2 33 列与空缺第 34–35 降水列、跨年份 TMY3、分数时区（`UTC+5.5`）、负海拔、8,784h 闰年及亚小时步长（`records_per_hour = 2, 4`）；
- 纯 MoonBit 多编码字节入口 `parse_epw_bytes(Bytes)`，无损支持 UTF-8 / UTF-8 BOM / UTF-16 LE/BE BOM 与 CRLF/LF，对非法序列、孤立代理项与 NUL 严格 Fail-Closed；
- 全纬无奇异 ENU 太阳位置与方位角（`compute_solar_position`）、晴空指数 `compute_clearness_index` 及 Liu-Jordan / Hay-Davies 倾斜面 POA 辐照转换（`compute_poa_irradiance`、`compute_tilted_solar_summary`）；
- ASHRAE 湿空气物性（Magnus-Tetens 湿露点、64 步二分精确湿球 `wet_bulb_temperature_c`、焓值、比容与空气密度 `moist_air_density_kg_m3`）及 ISO 2533 ISA 气压高度方程；
- 独立物理质量审计证书 `audit_epw`（时间连续性、闰年头校验、9 变量缺失率、白天辐射闭合、$k_t \le 1.2$、逐通道独立夜间零辐射、温湿/风场/气压边界、°C/°F 单位不变性与 SHA-256）；
- 建筑能耗与风资源分析：`compute_hdd_cdd`（HDD/CDD/HDH/CDH）、`compute_enthalpy_load_hours`、`compute_design_days`、`compute_wind_rose`、`compute_wind_power_density`（$\frac{1}{2}\rho v^3$ 与 NREL 分级）、`compute_thermal_comfort`（ASHRAE 55-2020 自适应舒适与 6 分区守恒）及 `diff_epw`；
- 离线可视化与导出：`render_climate_svg`、`render_wind_rose_svg`、`render_climate_html` 与三端逐字节一致的 `export_hourly_csv`；
- 14 子命令 Node.js CLI（`tools/epw.cjs`，Schema `moonbit.epw.v1`、16 MiB 防护、`--out --exclusive` 原子写盘与 `0`/`2`/`3` 退出码）、4 个 `cmd/*` 示例与独立消费包 `examples/public_consumer/`；
- 验证体系：强制 `moonc >= 1.0.0-rc3`，`73 / 73` 三后端 debug + `--release` 全量测试（含 `README.mbt.md` 6 项 `mbt check`、`--deny-warn` 零警告、非测试代码 0 `unwrap`/`_ => ()`）、`41 / 41` CLI 契约、10/10 变异归档拦截（`.moonignore` 严格排除 `verification/`）与 Python 3/NumPy/SciPy 7 气候（61,344h）对照（POA `3.43e-15`、风能 `2.08e-15`、闭合 `2.35e-15`、$k_t$ `0.00e+00`、湿球 `7.11e-15`），详表见 `VALIDATION.md`；
- **规范外非目标边界**：不包含多区域动态建筑整机 CFD/热网求解器（如 EnergyPlus C++）、桌面 GUI 编辑器及联网商业气象抓取客户端，专注离线确定性 `.epw` 标准内核。

## 原创与参考说明
- 规范与数据来源：无第三方源码移植；基于公有领域美国能源部 EnergyPlus `.epw` 数据字典（17 U.S.C. § 105）、NIST FIPS 180-4 SHA-256 及公开科学公式（Spencer 1971 / NOAA、Liu-Jordan 1960、Hay-Davies 1980、Alduchov-Eskridge 1996、ASHRAE Fundamentals & 55-2020、ISO 2533）洁净室独立实现，全部 8 份多气候算例均为原创合成（分级溯源见 `SOURCES.md` 与 `NOTICE`）。
- 许可证：逐字节 OSI 原文 Apache-2.0（`LICENSE` `11,358 B` LF，`.gitattributes` 锁定并在 CI 中校验 SHA-256）。
- MoonBit 化架构取舍：采用 MoonBit 1.0 `moon.mod`/`moon.pkg`、零拷贝 `StringView` 与强类型 `Result[T, EpwError]` 替代桌面工具隐式异常；离线 Python/NumPy/SciPy 验证脚本严格隔离于 `verification/verify_oracle.py` 并通过 `.moonignore` 与打包门禁强制排除出发布归档（不随包分发）；以纯 MoonBit API、跨端一致 CSV/SVG/HTML 与标准 JSON CLI 交付。
