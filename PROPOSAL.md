# `moonbit-epw`（`shirokawa2778/epw@0.1.0`）项目申报说明

---

## 1. 项目名称

**`moonbit-epw`（`shirokawa2778/epw@0.1.0`）——纯 MoonBit 1.0 美国能源部 EnergyPlus Weather（`.epw`）全标准 8,760 小时气象文件编解码器、太阳辐射闭合与湿空气物性质量审计器、暖通空调（HVAC）设计日与热舒适分析引擎及离线气候可视化库**

> 线上交付状态：GitHub 公开仓库 `https://github.com/shirokawa2778/moonbit-epw`、`mooncakes.io` 实发包 `https://mooncakes.io/docs/shirokawa2778/epw`（`shirokawa2778/epw@0.1.0`，HTTP 200 在线可安装：`moon add shirokawa2778/epw@0.1.0`）、GitHub Actions 全绿 CI `Run 52349227080`（`moonc v1.0.0-rc3`）。

---

## 2. 项目简介

`moonbit-epw` 是一个以 **完整符合美国能源部（U.S. DOE）EnergyPlus Weather File（`.epw`）数据字典规范** 为目标的 Clean-Room 纯 MoonBit 1.0 科学计算与建筑能耗气象基础设施库（要求 `moonc >= 1.0.0-rc1`，实测基于 `moonc v1.0.0-rc3+59b6157b9`），**零第三方运行时依赖（仅 `moonbitlang/core`）、零 C FFI**，全面支持 JavaScript（`js`）、WebAssembly GC（`wasm-gc`）和 Native（`native`）三后端，并在 **7 份完整年度气候文件（61,344 条 35 列逐时记录，涵盖北半球、南半球、北极极昼/极夜、沙漠、未来 2050 情景与 8,784 小时闰年）** 上实现三端 SHA-256 逐字节一致与 `< 1e-12` 浮点等价。

核心交付物包括：
1. **全规范 `.epw` 编解码器与多编码字节入口（`parser.mbt` / `writer.mbt`）**：Fail-Closed 逐行（1-based 行号诊断）解析并无损序列化全部 **8 行官方 EPW 文件头**（`LOCATION`、`DESIGN CONDITIONS`、`TYPICAL/EXTREME PERIODS`、`GROUND TEMPERATURES`、`HOLIDAYS/DAYLIGHT SAVINGS`、`COMMENTS 1`、`COMMENTS 2`、`DATA PERIODS`）与全部 **35 列逐时气象数据**；提供纯 MoonBit `parse_epw_bytes(Bytes)` 原生无损支持 **UTF-8、UTF-8 BOM、UTF-16 LE BOM、UTF-16 BE BOM** 及 CRLF/LF，严格拦截非法 UTF-8、超长编码、嵌入 NUL、奇数长度 UTF-16 与孤立代理项；完整覆盖 18 项官方缺失值哨兵（`99.9`、`999`、`9999`、`99999`、`999999`、`99`、`0.999` / `.999`）、8,760h 平年、8,784h 闰年（含 2 月 29 日）与亚小时步长（`records_per_hour = 2, 4`）。
2. **太阳位置、晴空指数、湿空气物性与物理质量审计引擎（`solar_psychro.mbt` / `audit.mbt`）**：基于 Spencer（1971）/ NOAA 太阳赤纬与时差方程逐时反算太阳天顶角 $\theta_z$ 与大气层外水平辐照 $ETR_h$，输出独立 `EpwAuditCertificate`，核验时间序列连续性、缺失率、白天辐射闭合 $|GHI - (DHI + DNI\cos\theta_z)|$、**晴空指数上界 $k_t = GHI / ETR_h \le 1.2$（防超大气层外辐射毛刺）**、夜间零辐射、热力学一致性（$T_{dp} \le T_{db} + \varepsilon$ 及 Alduchov-Eskridge Magnus-Tetens 相对湿度交叉验证）、风向风速边界、ISA 气压海拔合理性、摄氏/华氏度日单位不变性（`< 1e-12`）与规范文本 FIPS 180-4 SHA-256 指纹。
3. **建筑能耗、HVAC 设计日、焓值显潜冷负荷与热舒适分析引擎（`analytics.mbt`）**：提供采暖/制冷度日与度时（`HDD`/`CDD`/`HDH`/`CDH`，逐时积分与日均温双算法及 `°C`/`°F` 单位切换）、**ASHRAE 焓值显冷/潜冷负荷小时数与新风焓差能耗指标（`compute_enthalpy_load_hours`）**、ASHRAE 气候设计条件（`0.4%`/`1.0%`/`2.0%` 制冷干球 + 精确热力学并存湿球 `MCWB` 与焓值、`99.0%`/`99.6%` 采暖干球与日较差）、月/年 `GHI`/`DNI`/`DHI` 辐照量与峰值日照时数、16 方位风玫瑰、ANSI/ASHRAE 55-2020 自适应热舒适（`80%`/`90%` 接受带）与严格守恒的 6 分区生物气候小时统计，以及气候快照 `diff` 门禁。
4. **纯 MoonBit 离线可视化与 CLI 工具链（`viz.mbt` / `js/api.mbt` / `tools/epw.cjs`）**：零外部 CDN 依赖生成月温/舒适带与太阳辐照双联 SVG、16 方位极坐标风玫瑰 SVG 与单文件离线 HTML5 气候报告，并通过 11 个子命令的 Node CJS CLI 提供稳定 JSON Schema（`moonbit.epw.v1`）、UTF-8/UTF-16 BOM 严格解码、原子写盘（`--out --exclusive`）与确定性退出码（`0`/`2`/`3`）。

---

## 3. 项目方向与通用性说明

### 3.1 所属方向与通用抽象

本项目属于 **建筑能耗仿真、可再生能源评估与工业工程标准数据格式基础设施** 方向。U.S. DOE EnergyPlus Weather（`.epw`）是全球建筑性能仿真（EnergyPlus、OpenStudio、Radiance、Ladybug Tools、ESP-r、IES VE）及光伏发电系统建模领域最通用的逐时典型气象年（TMY/TMY3/CWEC/CSWD）与实测气象年（AMY）开放交换格式。`moonbit-epw` 不绑定任何单一建筑模型或站点，而是将任意合规 `.epw` 抽象为强类型 `EpwDocument`，统一输出物理质检证书、热工统计指标、快照差分与离线图表，可直接嵌入 Web/Wasm 浏览器端建筑气候分析器、CI 气象数据入库质检门禁以及 Native 高吞吐批量气候扫描流水线。

### 3.2 内置多气候区 8,760 小时 / 8,784 小时公开算例集

仓库 `examples/` 目录内随包提供 5 份原创物理合成的完整 8,760 小时 `.epw` 算例，另有 3 份内置全年度算例（`fixture_temperate_leap_8784`、`fixture_southern_temperate_tmy`、`fixture_arctic_polar_tmy`），完整覆盖南北半球、高纬极昼/极夜、闰年与异常注入场景：
- `examples/temperate_tmy.epw`：温带大陆高原气候（`40.00°N, -105.25°W, 1,655 m`，8,760h），兼具显著采暖与制冷需求及高太阳辐照；
- `examples/hot_arid_tmy.epw`：炎热干旱沙漠气候（`33.43°N, -112.02°W, 339 m`，8,760h），高制冷度日与高晴空直射比（DNI）；
- `examples/cold_subarctic_tmy.epw`：寒冷亚北极高纬气候（`64.82°N, -147.87°W, 138 m`，8,760h），极端采暖负荷与冬夏超长昼夜光周期变化；
- `examples/temperate_future_2050.epw`：未来 2050 年增温情景（平均干球 `+2.5 °C`、辐照 `+3%`，8,760h），与 `temperate_tmy.epw` 配对用于气候演进 `diff` 门禁测试；
- `examples/defective_audit.epw`：多故障负向质检算例（8,760h，显式注入白天辐射闭合误差、夜间正辐射、露点高于干球、风向越界与 500 小时缺失段），用于验证审计器 Fail-Closed 拦截（退出码 `3`）；
- 内置全球边界气候算例：南半球悉尼气候 `fixture_southern_temperate_tmy`（`-33.87°S, +151.21°E, TZ +10`，南半球夏季在 1 月）、北极圈特罗姆瑟气候 `fixture_arctic_polar_tmy`（`+69.65°N, +18.96°E, TZ +1`，6 月 21 日 24/24h 极昼、12 月 21 日 0/24h 极夜）以及 2024 闰年 8,784h 算例 `fixture_temperate_leap_8784`。

### 3.3 生态查重收据与相邻包差异化对比（2026-12-28）

我们于 **2026-12-28** 对本地 `.moonbit-sdk-rc3` 全量 **`4,936` 个 `mooncakes.io` 包索引** 与 **实时 GitHub `language:MoonBit` 仓库** 执行了概念与同义词级别检索（检索词：`epw, energyplus, tmy, tmy3, hdd, cdd, building-energy, ashrae-55`）：
- **检索结果**：`mooncakes.io` 上与 EnergyPlus Weather（`.epw`）/ TMY 建筑能耗气象文件解析和审计相关的包数量为 **0**，GitHub `language:MoonBit` 检索结果亦为 **0**。
- **与现有气象/新能源相邻包的定位差异及生态衔接**：

| 现有 Mooncakes / 生态相邻包 | 已知版本与核心定位 | 与 `moonbit-epw` 的核心能力差异 | 具体生态衔接与互补落地场景 |
|---|---|---|---|
| `SupremeHuaji/MoonMet@0.1.0` | 受 MetPy 启发的大气气象物理计算（气块理论、CAPE 对流有效位能、动力气象学） | 无 `.epw` 8 头/35 列 8,760h 文件编解码、无太阳辐射闭合与 $k_t$ 质检、无 HDD/CDD/HDH/CDH 与 ASHRAE 55 建筑热舒适分析 | `moonbit-epw` 负责从工业 `.epw` 文件中提取经过物理闭合校验的逐时温湿压与风场序列，可作为上游数据入口配合气象物理库开展区域大气边界层研究 |
| `mwqcodex/moonwind` & `jshsj124/moonaerowx@0.1.0` | 航空气象电报解析（METAR / TAF / 高空风预报） | 面向实时航空气象报文，非美国能源部 EnergyPlus 8,760 小时建筑仿真气候数据集，不含辐射闭合、度日与 HVAC 设计日分析 | 面向不同工程领域；在机场航站楼等交通建筑设计中，可将航空观测报文与 `moonbit-epw` 的多年 TMY `.epw` 设计日指标对照评估 |
| `mwqcodex/moonaqi@0.3.0` | 空气质量指数（AQI）查表与分级计算 | 聚焦大气污染物浓度分级，不涉及逐时太阳辐射、湿空气湿球温度求解与建筑能耗热工分析 | 可与 `moonbit-epw` 的自然通风潜在小时数（`natural_ventilation_hours`）及新风节能器小时（`economizer_hours`）结合，评估新风过滤与自然通风切换策略 |
| `jiujitong/solar-sim@0.2.0` | 光伏组件（PV panel）I-V 特性与发电仿真 | 专注电池片/组件电学特性建模，不自带标准 `.epw` 气象文件解析与太阳辐射质量审计 | **直接生态上下游衔接**：`moonbit-epw` 可直接解析并审计任意标准 TMY `.epw` 文件，为 `jiujitong/solar-sim@0.2.0` 等光伏与建筑能耗工具提供经辐射闭合与 $k_t$ 认证的逐时 `GHI`/`DNI`/`DHI` 与环境干球温度输入流 |

---

## 4. 预期使用场景（3 个端到端可复现案例）

### 场景 1：建筑暖通（HVAC）冷热源选型、焓值显潜负荷评估与离线气候报告生成

- **面向用户与痛点**：建筑性能仿真工程师、绿建咨询顾问需要在无桌面 EnergyPlus 安装环境（如浏览器 Wasm 工具或 CI 流水线）下快速评估项目所在地的全年冷热负荷、新风显热/潜热除湿小时数、ASHRAE 气候设计日及被动式节能潜力。
- **真实输入与命令**：
  ```bash
  node tools/epw.cjs hdd-cdd --hdd-base 18.0 --cdd-base 18.0 --unit c examples/temperate_tmy.epw
  node tools/epw.cjs design-days examples/temperate_tmy.epw
  node tools/epw.cjs design-days examples/hot_arid_tmy.epw
  node tools/epw.cjs render-html --out climate_report.html --exclusive examples/temperate_tmy.epw
  ```
- **可复现数值输出**：
  - 温带高原站点 `Boulder-Ref`（`examples/temperate_tmy.epw`，8,760h）：年均干球 `11.50 °C`，`HDD(18°C) = 3056.95 °C·d`（`HDH = 73,366.80 °C·h`）、`CDD(18°C) = 684.07 °C·d`（`CDH = 16,417.60 °C·h`），焓值冷负荷 `1,371 h`（显冷 `1,257 h`、潜冷 `1,473 h`、新风节能器 `7,389 h`、新风冷却焓差指数 `15,368.61 kJ·h/kg`），年总 `GHI = 1848.85 kWh/m²`（峰值日照 `5.07 h/d`），ASHRAE `0.4%` 制冷设计干球 `33.00 °C`（并存湿球 `MCWB = 23.31 °C`），`99.6%` 采暖设计干球 `-10.10 °C`，主导风向 `WNW`（静风率 `10.87%`），ASHRAE 55 `80%` 自适应舒适 `1,565 h`（`17.87%`），生成 `30,274 B` 自包含双 SVG 离线 HTML5 气候报告。
  - 炎热干旱站点 `Phoenix-Ref`（`examples/hot_arid_tmy.epw`，8,760h）：`CDD(18°C) = 2872.54 °C·d`、`HDD(18°C) = 609.33 °C·d`，年总 `GHI = 2262.05 kWh/m²`，`0.4%` 制冷干球 `44.60 °C`（`MCWB = 27.09 °C`）。

### 场景 2：光伏仿真与能耗数据湖 CI 质检门禁（Fail-Closed 辐射闭合与晴空指数 $k_t$ 审计）

- **面向用户与痛点**：气象站实测转制的自定义 `.epw` 文件（常见 Windows UTF-16 BOM 或 UTF-8 BOM 导出）易出现太阳辐射通道错位（导致 $GHI \ne DHI + DNI\cos\theta_z$、超大气层外毛刺 $k_t > 1.2$ 或夜间非零辐照）、温湿度倒挂（$T_{dp} > T_{db}$）或缺失值超标；若直接送入 EnergyPlus 或 `jiujitong/solar-sim@0.2.0` 光伏仿真，会导致隐蔽的发电量与冷负荷失真。
- **真实输入与命令**：
  ```bash
  node tools/epw.cjs audit examples/temperate_tmy.epw       # 退出码 0（认证通过）
  node tools/epw.cjs audit examples/defective_audit.epw     # 退出码 3（质检拦截）
  ```
- **可复现数值输出**：
  - `examples/temperate_tmy.epw` 返回退出码 `0`：`certified = true`，白天辐射闭合 RMSE `0.0289 Wh/m²`，最大晴空指数 `max_clearness_index_kt = 0.7427`（`clearness_index_violations = 0`），Magnus-Tetens RH RMSE `0.0290%`，摄氏/华氏单位不变性误差 `4.46e-16`，规范 SHA-256 `c72e4e852b25558c627ced26d0c78fa4f89c63913c7bd1e2bcf74b1c24ba1300`。
  - `examples/defective_audit.epw` 返回退出码 `3`：`certified = false`，检出全部 6 项物理与覆盖违规（白天最大辐射闭合误差 `> 200 Wh/m²`、夜间正辐射、露点高于干球、Magnus RH 异常、风向 `425°` 越界及 500 小时缺失段 `5.71% > 5.0%`）；且负向防篡改测试证明即使人为保持辐射闭合精确成立、仅将 $GHI$ 放大至 $1.45 \cdot ETR_h$，仍会被 `k_t > 1.2` 规则独立拦截。

### 场景 3：气候变化韧性评估与 TMY vs 2050 情景自动化差分门禁

- **面向用户与痛点**：绿色建筑全生命周期碳排评估需要对比历史典型气象年（TMY）与未来气候变暖情景（Morphing / CMIP6 2050 EPW），量化采暖负荷降幅、制冷设备扩容需求及设计日漂移。
- **真实输入与命令**：
  ```bash
  node tools/epw.cjs diff --max-temp-delta 0.5 examples/temperate_tmy.epw examples/temperate_future_2050.epw
  ```
- **可复现数值输出**：
  - 返回退出码 `3`（触发 `0.5 °C` 漂移阈值告警）：`mean_temp_delta_c = +2.5011 °C`，`hdd_hourly_delta = -567.56 °C·d`（采暖度日下降 `18.6%`），`cdd_hourly_delta = +345.33 °C·d`（制冷度日激增 `50.5%`），`cooling_04_delta_c = +2.90 °C`，`annual_ghi_delta_kwh_m2 = +55.46 kWh/m²`（`+3.00%`）。若对无损回环输出执行 `diff --max-temp-delta 1e-12`，则以退出码 `0`、`max_abs_temp_diff_c = 0.0` 通过。

---

## 5. 拟实现的核心功能与验证边界

### 5.1 规范内核心符合性范围（In-Spec Core Scope，已全部实现并验证）

| 模块文件 | 核心公开 API / 组件 | 功能与验证覆盖 |
|---|---|---|
| `types.mbt` | `EpwDocument`、`EpwLocation`、`EpwDesignConditions`、`EpwTypicalExtremePeriods`、`EpwGroundTemperatures`、`EpwHolidaysDaylightSavings`、`EpwDataPeriods`、`EpwRecord`、`EpwError`（含 `InvalidEncoding`）、`TempUnit`、18 个 `is_missing_*` 哨兵函数、`EnthalpyLoadReport` | 完整建模 DOE EPW 全部 8 行文件头、35 列逐时记录、官方缺失值哨兵与带 1-based 行号的 Fail-Closed 错误类型 |
| `parser.mbt` & `writer.mbt` | `parse_epw`、`decode_epw_bytes`、`parse_epw_bytes`、`serialize_epw`、`is_leap_year`、`days_in_month`、`day_of_year` | 零拷贝 `StringView` 解析；纯 MoonBit **UTF-8 / UTF-8 BOM / UTF-16 LE BOM / UTF-16 BE BOM** 严格解码（拒绝超长 UTF-8、孤立代理项、嵌入 NUL 与截断字节）；`.999` 前导小数点与科学计数法；平年 8,760h / 闰年 8,784h / 亚小时 `records_per_hour = 2, 4`；严格校验 `LeapYearObserved`（绝不静默忽略）与经纬度/日期合法性；无损往返序列化 |
| `solar_psychro.mbt` | `compute_solar_position`、`solar_position_for_record`、`compute_clearness_index`、`sat_vapor_pressure_pa`、`rh_from_db_dp`、`dew_point_from_db_rh`、`humidity_ratio`、`moist_air_enthalpy_kj_kg`、`wet_bulb_temperature_c`、`compute_psychro_state`、`isa_standard_pressure_pa`、`celsius_to_fahrenheit`、`delta_f_to_c` | Spencer（1971）/ NOAA 全球太阳位置（含南半球与北极极昼/极夜零 NaN/零除零）、晴空指数 $k_t = GHI / ETR_h$、Alduchov-Eskridge（1996）饱和水汽压、64 步单调二分精确求解 ASHRAE 绝热饱和湿球方程（与 SciPy `brentq` 最大误差 `7.11e-15 °C`）、ISO 2533 ISA 气压高度方程 |
| `audit.mbt` | `audit_epw`、`AuditConfig`、`EpwAuditCertificate` | 独立核验时间连续性、闰年头一致性、9 项核心变量缺失率、白天辐射闭合 RMSE/Max、**晴空指数上界 $k_t \le 1.2$**、夜间零辐射、负辐射、露点/干球倒挂、Magnus RH 偏差、风场边界、ISA 气压偏差、°C/°F 单位不变性（`< 1e-12`）、非零有效样本防自洽幻觉及规范 SHA-256 |
| `analytics.mbt` | `compute_hdd_cdd`、`compute_enthalpy_load_hours`、`compute_design_days`、`compute_solar_summary`、`compute_wind_rose`、`compute_thermal_comfort`、`diff_epw` | 双算法 HDD/CDD + HDH/CDH、ASHRAE 焓值显冷/潜冷负荷小时与新风能耗指标、线性插值分位数 ASHRAE 设计日 + MCWB + 焓值、月/年辐照与峰值日照、16 方位 4 风速档风玫瑰、ASHRAE 55-2020 `80%`/`90%` 自适应舒适与严格互斥守恒 6 分区生物气候小时、快照 `diff` 门禁 |
| `viz.mbt` & `sha256.mbt` | `render_climate_svg`、`render_wind_rose_svg`、`render_climate_html`、`sha256_string_hex`、`sha256_bytes_hex` | 纯 MoonBit 零外部依赖离线 SVG/HTML5 渲染（严格 XML 转义）与流式 FIPS 180-4 SHA-256 摘要器 |
| `js/api.mbt` & `tools/epw.cjs` | 14 个 CJS `#export_name` 导出函数、11 个 CLI 子命令 | 支持 `--stdin`/`-`、严格 UTF-8 / UTF-16 LE/BE BOM 解码（拒绝损坏字节与 NUL）、`--max-kt`、`--out --exclusive` 原子写盘、Schema `moonbit.epw.v1`、确定性退出码 `0`/`2`/`3` |
| `cmd/main`、`cmd/audit_suite`、`cmd/render_charts`、`cmd/render_report`、`examples/public_consumer` | 4 个可运行演示程序 + 独立外部消费包 | 在隔离 `moon work` 工作区中验证三后端（`js`/`wasm-gc`/`native`）公开包导入、UTF-16 LE BOM 字节解析及逐字节一致输出 |

### 5.2 验证结果与实测性能基准（详见证据报告 `VALIDATION.md`）

- **三后端单元测试与文档测试**：**`59 / 59 PASS` × 3 后端**（`js`、`wasm-gc`、`native`，`--deny-warn`），包含 `README.mbt.md` 中 `5` 个可执行 `mbt check` 文档测试及 `gold_standard_test.mbt` 中 `18` 项高信号对抗/负向篡改/多编码/南北半球/极昼极夜/亚小时测试；全库非测试 `.mbt` 文件（含 `js/`、`viz.mbt`、`cmd/*`、`examples/public_consumer/`）中 `unwrap()` / `panic()` / `abort()` / `todo()` / `Err(_) => ()` / `_ => ()` 出现次数严格为 **0**。
- **独立 Python 3 + NumPy `2.5.1` + SciPy `1.18.1` 对照验证（`verification/verify_oracle.py`）**：对全部 **7 份完整年度气候（61,344 条逐时记录，含南半球悉尼、北极圈特罗姆瑟极昼/极夜与 8,784h 闰年）** 独立解析并交叉核验，最大误差为：太阳辐射闭合 `2.35e-15 Wh/m²`、晴空指数 $k_t$ **`0.00e+00`**、Magnus RH `2.39e-16%`、SciPy `brentq` 湿球 `MCWB` `7.11e-15 °C`、ASHRAE 焓值冷负荷指数相对误差 `9.38e-16`、年 `GHI` `4.32e-12 kWh/m²`、`HDD`/`CDD`/`HDH`/`CDH` `1.82e-12`、摄氏/华氏单位不变性 `<= 1.74e-15`；16 方位风玫瑰与 ASHRAE 55 舒适小时整数完全一致；`js`/`wasm-gc`/`native` 三端在 61,344 条逐时记录上 SHA-256 完全一致。
- **CLI 契约与包归档抗篡改门禁**：`tools/ci-consumers.py` 通过 **33 / 33** 真实子进程契约测试（含 UTF-16 LE/BE BOM 字节等价、`--max-kt` 拦截与 HDH/CDH/焓负荷检查）；`tools/ci-public-consumer.py` 在三后端验证外部消费包一致通过；`tools/ci-package.py` 验证真实 `moon package` 压缩包（含 `PROPOSAL.md` 与 `tools/bench_perf.py`）并拦截 **9 / 9** 恶意篡改归档。
- **Release 端到端实测性能（`tools/bench_perf.py`，1 次预热 + 5 次计时中位数，7 份完整年度 EPW = 61,344 条 35 列逐时记录，含序列化 + 解析 + 太阳闭合与 $k_t$ 审计 + 湿球求解 + 全套度日/焓负荷/设计日/风玫瑰/舒适分析 + SHA-256）**：
  - **Wasm-GC (`moonrun`)**：**`630.49 ms`**（min `624.27 ms`，单份 8,760h EPW 约 **`90.07 ms`**，~97,296 records/s）
  - **Native (Release)**：**`852.80 ms`**（min `825.68 ms`，单份约 **`121.83 ms`**，~71,932 records/s）
  - **JavaScript (Node v24)**：**`1358.01 ms`**（min `1258.75 ms`，单份约 **`194.00 ms`**，~45,172 records/s）

### 5.3 规范外非目标边界（Out-of-Spec Non-Goals）

为保持核心标准清晰无矛盾，以下属于 `.epw` 气象文件标准之外的独立系统/应用层能力，明确划为规范外非目标（不影响对任意合规 `.epw` 文件的完整兼容）：
- 不包含多区域动态建筑热网/流体动力学整机仿真引擎（如完整 EnergyPlus C++ CTF/CFD 传热求解器）；
- 不包含桌面 GUI 气象编辑器或交互式地图瓦片服务；
- 不内置联网爬虫或专有商业气象数据库 API 客户端（如 NREL NSRDB / ERA5 在线抓取或卫星云图反演辐照模型），仅专注离线确定性 `.epw` 标准文件处理与分析。

---

## 6. 项目原创性说明

本项目为 **100% Clean-Room 独立原创实现**：所有 MoonBit 源代码（`types.mbt`、`parser.mbt`、`writer.mbt`、`solar_psychro.mbt`、`analytics.mbt`、`audit.mbt`、`viz.mbt`、`sha256.mbt`、`fixtures.mbt`、`js/api.mbt`、`cmd/*`、`examples/public_consumer`）、5 份 8,760 小时 `.epw` 物理合成算例及内置南半球/极地/闰年算例、Node.js CLI（`tools/epw.cjs`）及全套 Python 独立对照与 CI 校验脚本均从零自主编写，未拷贝或翻译任何第三方 EnergyPlus、Ladybug 或 MetPy 源代码，亦未夹带任何第三方专有气象数据文件。

---

## 7. 依赖与参考项目说明

1. **运行时依赖**：**零第三方运行时依赖**，仅依赖 MoonBit 官方标准库 `moonbitlang/core`（`math`、`string`）；零 C FFI。
2. **规范与测试数据三级溯源（详见 `SOURCES.md` 与 `NOTICE`）**：
   - **第一级（原创合成，Apache-2.0）**：全部 MoonBit 源码、5 份 8,760 小时 `.epw` 合成算例（`examples/*.epw`）及内置南半球悉尼、北极特罗姆瑟与 8,784 小时闰年算例；
   - **第二级（公有领域技术文档，17 U.S.C. § 105）**：美国能源部（U.S. DOE）EnergyPlus Auxiliary Programs `.epw` 数据字典（8 行文件头、35 列字段与缺失值哨兵）、NIST FIPS PUB 180-4 SHA-256 常量与标准测试向量；
   - **第三级（公开科学公式事实性互操作重编码）**：Spencer（1971）/ NOAA 太阳位置方程、NREL SERI-QC 晴空指数 $k_t = GHI / ETR_h$ 物理边界、Alduchov & Eskridge（1996）Magnus-Tetens 饱和水汽压公式、ASHRAE Handbook — Fundamentals 湿空气焓/显潜负荷与湿球平衡及气候设计分位数定义、ANSI/ASHRAE Standard 55-2020 自适应舒适中性线（$t_{\text{comf}} = 0.31\,t_{\overline{pma}(\text{out})} + 17.8\ ^\circ\text{C}$）与 ISO 2533 ISA 气压高度公式。
3. **离线对照工具隔离声明**：`verification/verify_oracle.py` 仅在本地开发与 CI 阶段作为独立外部进程调用 Python 3、NumPy 与 SciPy 执行数值交叉验证；Python、NumPy、SciPy **未链接、未拷贝、未随 MoonBit 核心库分发**。
4. **开源许可证**：采用逐字节 OSI 官方原文 **Apache License, Version 2.0**（`LICENSE` 文件 `11,358` 字节，LF 换行，`.gitattributes` 锁定 `LICENSE text eol=lf`，SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`，并在 `tools/verify-package.py` 与 `verification/verify_oracle.py` 中强制校验）。

---

## 8. GitHub 仓库、Mooncakes 包与提交记录

- **仓库地址**：`https://github.com/shirokawa2778/moonbit-epw`（公开可匿名克隆）。
- **Mooncakes 在线包**：已实发上线 `https://mooncakes.io/docs/shirokawa2778/epw`（`shirokawa2778/epw@0.1.0`，HTTP 200 在线验证通过，支持 `moon add shirokawa2778/epw@0.1.0`，registry checksum `be4514807488a4c5...`）。
- **提交记录与绿灯 CI 实证**：仓库在 `main` 分支保留 **13 个分阶段可追溯 Git 提交**（覆盖规范底座、编解码器、太阳/湿空气物理与审计、离线可视化、CJS/CLI/示例、41 项初版测试、11 步 CI 与 SciPy 对照、初版文档、金标准多编码/$k_t$/焓负荷/极地/南半球 59 项测试升级、文档同步、官方命名空间绑定及实发上线证据回填）；GitHub Actions CI（`Run 52349227080`，`https://github.com/shirokawa2778/moonbit-epw/actions/runs/52349227080`）已在 `moonc v1.0.0-rc3` 上全绿通过全部检查：`.github/workflows/ci.yml` 全量执行 `moonc >= 1.0.0-rc1` 下限校验、`moon fmt --check`、`moon info --target wasm-gc` 接口冻结比对、`moon check --target all --deny-warn`、三后端 59 项测试与 Release 构建、7 气候 61,344 条记录三后端性能基准、9 变异体包归档校验、33 项 CLI 子进程契约、三后端独立外部消费包验证及 Python/NumPy/SciPy 独立物理对照。
