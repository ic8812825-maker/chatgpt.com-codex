# Манифест свидетельств

- BASE_SHA: `6d3555bb25b4a1387529c08ccfe4bb58e3589971`. HEAD work при старте совпал с SHA владельца. [Зафиксированный снимок](https://github.com/ic8812825-maker/chatgpt.com-codex/tree/6d3555bb25b4a1387529c08ccfe4bb58e3589971/AGR-IMA)
- Root tree: `aaa04d4b52908a8e79281f68828412f6b9330ea0`. [Рекурсивное дерево GitHub](https://api.github.com/repos/ic8812825-maker/chatgpt.com-codex/git/trees/aaa04d4b52908a8e79281f68828412f6b9330ea0?recursive=1)
- Нормы: [EXECUTION_POLICY](../../EXECUTION_POLICY.md), [PROJECT_CONTRACT](../../PROJECT_CONTRACT.md), [R14](../../contracts/R14_RESEARCH_CONTRACT.md), [BE](../../contracts/BE_DEFINITIONS.md). Исторические источники: [SOURCE_REGISTER](../../SOURCE_REGISTER.md), [SOURCE_MANIFEST](../../historical/SOURCE_MANIFEST.md), [RELEASE_REGISTER](../../releases/RELEASE_REGISTER.md).
- Первичные пересчёты: [R](../R14_09U12R_JOINT_DEFENSIVE_HARVEST.md), [S](../R14_09U12S_SECOND_REVERSAL.md), [T](../R14_09U12T_DYNAMIC_SECOND_REVERSAL.md), [U](../R14_09U12U_EARLY_FUNDING.md), [V](../R14_09U12V_PARTIAL_RISK.md), [W](../R14_09U12W_DELAYED_DEFENSE.md), [X](../R14_09U12X_DELAYED_HARVEST.md), [Y](../R14_09U12Y_HARVEST_LIQUIDATION.md). Независимый расчёт составлен по формулам, ручным неравенствам и вспомогательной целочисленной арифметике в памяти. Сравнение кода и ручного результата отмечено по каждому классу в 06.
- Доказательство исполнения workflow отсутствует для AGR-IMA. См. [матрицу исполнения](09_TEST_COVERAGE_AND_EXECUTION.md). Внешнего рецензента не было. Проверенный diff и FINAL_SHA сообщаются после публикации.

## История, затрагивающая AGR-IMA

История GitHub API зафиксирована по пути AGR-IMA и BASE_SHA. Порядок выдачи сохранён. Это происхождение файлов и этапов, без утверждения, что каждый исторический diff полностью рецензирован.

| SHA | Дата Git UTC | Сообщение |
|---|---|---|
| `6d3555bb25b4a1387529c08ccfe4bb58e3589971` | 2026-11-29 | agr-ima(r14-09u12y): conditional repeated harvest to funded flat |
| `e28a98647ac11dcb98a9cc5366207faa5682d6e9` | 2026-11-29 | agr-ima(r14-09u12x): conditional delayed defense harvest funding |
| `c6e4969bed6dc35654ef9221043e13126dd36963` | 2026-11-29 | agr-ima(r14-09u12w): delayed defense and five-ticket reversal funding |
| `2882795cf1fe82170f83c90b6102379d43bf371e` | 2026-11-29 | agr-ima(r14-09u12v): partial funding symmetric risk obstruction |
| `34795c0febd72f203d1d00de6b052bd484b20fd0` | 2026-11-29 | agr-ima(r14-09u12u): early reversal endpoint funding and ticket constraint |
| `697455a676f41a8fd3a10a0e29831b413eee3ca0` | 2026-11-29 | agr-ima(r14-09u12t): dynamic second reversal funding obstruction |
| `9acb25a843f2beca83cab42316ea0007e6d647fc` | 2026-11-29 | agr-ima(r14-09u12s): second reversal funding lower bounds |
| `48158b519ef2da6fe189759f3a0312d4f8214a1c` | 2026-11-29 | agr-ima(r14-09u12r): joint defensive exposure and fifth-ticket harvest |
| `1abc5f47d64fcb83075f6aea6b439cea17fc2b98` | 2026-11-29 | agr-ima(r14-09u12q): amplitude optimization and adverse branch obstruction |
| `fa9b8586898182530f3edb9eb93b78c1ed8125e5` | 2026-11-29 | agr-ima(r14-09u12p): five-ticket conditional harvest and liquidation |
| `dc8459f631c2dcde3253ea1238498d62294b03f4` | 2026-11-29 | agr-ima(r14-09u12o): conditional retained return harvest benchmark |
| `fefbae3fcb930f1ce5976b02a76dc53bba51adca` | 2026-11-29 | agr-ima(r14-09u12n): funded reversal bridge and fixed-net obstruction |
| `8f9f47f21fd8a8733fd6fc3439d01dd0c4d39e25` | 2026-11-29 | agr-ima(r14-09u12m): multistage retained net policy |
| `02d788074330af42917831b5bc95ef8e02a36c16` | 2026-11-29 | agr-ima(r14-09u12l): dynamic retained net on adverse segment |
| `843128a39e021f9af872069b6975d91c1367f0f7` | 2026-11-29 | agr-ima(r14-09u12k): dual branch endpoint frontier |
| `26c8a0dddb3c70b16b05f46f13215c5faa887527` | 2026-11-29 | agr-ima(r14-09u12j): reserve target frontier and adverse rank |
| `8da5af25ca66b90e9aac7dabd6c0302ebf625599` | 2026-11-29 | agr-ima(r14-09u12i): joint reversal and funded liquidation frontier |
| `bffb3829c4932414eb75b9e38e4e6a8fec06dbdb` | 2026-11-29 | agr-ima(r14-09u12h): exact reset funding gap certificate |
| `37abe860c6df7f059eee54a03469d32c72a1a6f3` | 2026-11-29 | agr-ima(r14-09u12g): direct reversal and crossing certificate |
| `1febbd4b5f9840b56e23052faca8d626e3f57654` | 2026-11-29 | agr-ima(r14-09u12f): bounded funded multiaction search |
| `8c9b7ce733e91c034277f8005e2cc1abe2413a3a` | 2026-11-29 | agr-ima(r14-09u12e): funded multi-leg single-operation frontier |
| `889e734bea0ceed4f5879b83335e0cf0183ee6d6` | 2026-11-29 | agr-ima(r14-09u12d): structural minimax net certificate |
| `49eaa4bf15d386f87745b42db173a2addfd0b997` | 2026-11-29 | agr-ima(r14-09u12c): one-shot intramove hedge frontier |
| `73991bb119003b61f867fd38629fade89f61d19d` | 2026-11-29 | agr-ima(r14-09u12b): fixed-lot conditional regeneration |
| `173ec9f48e3fcbf3e669510a3db126959c125d2c` | 2026-11-29 | agr-ima(r14-09u12a): conditional regenerative reversal ladder |
| `1f09f64d1c19892a023a686466f154b9430e98a6` | 2026-11-29 | agr-ima(r14-09u11z): funded neutral-to-flat reset bridge |
| `aa96b5d7ea73f6ea93441f0d716e9a8146ba4ae4` | 2026-11-29 | agr-ima(r14-09u11y): mandatory 300 retained versus reset benchmark |
| `f1dd86bb958e8696c8fcd5a7c0352a0febb53736` | 2026-11-29 | agr-ima(r14-09u11x): neutral outcome space and adverse viability rank |
| `63486e9e2cbe64fc8fe6c77a42b1823d2f37f356` | 2026-11-29 | agr-ima(r14-09u11w): bounded multi-cycle neutral search |
| `7cf66484cec5a61906702efb54175f2d7cf3aa67` | 2026-11-29 | agr-ima(r14-09u11v): joint neutral reduction and reinvestment |
| `08f67be50b6bcc59417593bed0a1b5d81541aced` | 2026-11-29 | agr-ima(r14-09u11u): adaptive neutral group reinvestment |
| `47ee7aafd7879eded3a09c6d3c0290d900cada8e` | 2026-11-29 | agr-ima(r14-09u11t): neutral trailing stage bounds |
| `d4c5a0e4dbc24b516567511b0d8339d42833df9c` | 2026-11-29 | agr-ima(r14-09u11s): conditional neutral overlay regeneration |
| `daac55e82c7377c289659fcc0b7e3edc1f7d9339` | 2026-11-29 | agr-ima(r14-09u11r): bounded neutral multileg release frontier |
| `160201e639e58480b933a9a7096f1e2d49570bee` | 2026-11-29 | agr-ima(r14-09u11q): restricted funded emergency frontier |
| `0434d8e574f975b286fbf41fba8612949fa8a539` | 2026-11-29 | agr-ima(r14-09u11p): funded reentry and global peak guard |
| `297d0751e0b01daba32289e8fdf976dfc2a98ae7` | 2026-11-29 | agr-ima(r14-09u11o): trailing protection with conservative epoch peak bounds |
| `14cde94cf0b6134f756392c1d4c703141034e01a` | 2026-11-29 | agr-ima(r14-09u11n): optimize sequential stage geometry by dominance DP |
| `7c7f65ad90334f07526b306bde8ec290cb0d4a32` | 2026-11-29 | agr-ima(r14-09u11m): sequential protected profit reinvestment |
| `2b589a0c1a9ac4c6a8b13a779d89da435c1cdcd0` | 2026-11-29 | agr-ima(r14-09u11l): single-use asymmetric regenerative kernel |
| `a4403615bacab9e0e4510c9b711b4d17497f9e0f` | 2026-11-29 | agr-ima(r14-09u11k): protected reset and conditional reserve invariant |
| `b7b9d6d9a6ca458be3c18174065e7ce49d821c08` | 2026-11-29 | agr-ima(r14-09u11j): exact funding gap and conditional reset bridge |
| `28d79b6a1ff74c3e84e2593a321153718681e824` | 2026-11-29 | agr-ima(r14-09u11i): compare funded retained reversal and flat epoch reset |
| `5f4fc05b0c8fe9326ba148e90bb14a49660a824b` | 2026-11-29 | agr-ima(r14-09u11h): adverse segment and same-epoch survival bound |
| `b0a185a302cb0c17af821968e109b0417c9d2bb3` | 2026-11-29 | agr-ima(r14-09u11g): protected reserve and matched structural reduction |
| `c4b39bc523e0c6b7df66b52f82a0e22e31777276` | 2026-11-29 | agr-ima(r14-09u11f): adaptive reserve reinvestment return frontier |
| `bf17705964b683d8479576a00bffbcbd6bbb9354` | 2026-11-29 | agr-ima(r14-09u11e): minimum reserve positive return frontier |
| `ef0190583d0ee1c3cc8e92f27700b38da8d1417b` | 2026-11-29 | agr-ima(r14-09u11d): fund all sequential endpoint branches |
| `dba08a83e18db5d10711be265f01afd4f58a148c` | 2026-11-29 | agr-ima(r14-09u11c): causal two-stage five-position minimax |
| `aeceb44e716156d84069a46678499a262fecc9b9` | 2026-11-29 | agr-ima(r14-09u11b): dual overlay dominance and minimax frontier |
| `f96d117b6712e419b9604acc64a6e1f549be323c` | 2026-11-29 | agr-ima(r14-09u11a): conditional retained basket harvest frontier |
| `925c15ff954eb365723a146cc85158cf31c44dfb` | 2026-11-29 | agr-ima(r14-09u10z): funded structural reversal endpoint frontier |
| `99a748afc037a60b764eb275516c0e802b2ebc2a` | 2026-11-29 | agr-ima(r14-09u10y): funded partial-close and hedge frontier |
| `e2e2385b1d6f59432d8d4cfa57e26db8e4ca1147` | 2026-11-29 | agr-ima(r14-09u10x): exact structural hysteresis frontier |
| `073d6ebd0f2a3d85231219504eb72ae8359a05cf` | 2026-11-29 | agr-ima(r14-09u10w): closed oscillation money invariant |
| `2efe2d60c4c10bc03559067b1a86a162d0c39618` | 2026-11-29 | agr-ima(r14-09u10v): conditional moving corridor renewal frontier |
| `89aa484141ca2d71341e927121808ef5a1748124` | 2026-11-29 | agr-ima(r14-09u10u): viability rank and geometry benchmark |
| `c1c9e689282f3655daed8d39abcba80b20894439` | 2026-11-29 | agr-ima(r14-09u10t): exact relaxed two-wall signed net minimax |
| `9bd9dee7207c4c2127a651b5f046b71bb679a27c` | 2026-11-29 | agr-ima(r14-09u10s): causal adaptive harvest allocation |
| `2351d16f507ee459f1a74fdc323aee646230982f` | 2026-11-29 | agr-ima(r14-09u10r): three-stage robust harvest allocation benchmark |
| `9f7e409226f41b2c09686dc873fa14ae4aaa811c` | 2026-11-29 | agr-ima(r14-09u10q): restricted harvest ratio optimization |
| `7e6127728a341697ac7477285f8d0e24940b5c82` | 2026-11-29 | agr-ima(r14-09u10p): conditional joint harvest retention renewal |
| `6bea050d085800dc9ec3b28fda7589e38b96256b` | 2026-11-29 | agr-ima(r14-09u10o): exact finite adverse distance dynamic program |
| `efc925ac25affb49ccd76186ecf3456a4e0fee30` | 2026-11-29 | agr-ima(r14-09u10n): dynamic reversal frontier and excursion correction |
| `3c14b0bdce52fc1338ee4b205c39f17b9b441df0` | 2026-11-29 | agr-ima(r14-09u10m): asymmetric bounded excursion certificate |
| `fb045a8e3a1ae9cfcf46d923ca13729dbb3e9be2` | 2026-11-29 | agr-ima(r14-09u10l): asymmetric retained-entry cycle certificate |
| `b3b1ddc1782ff0e24a2b3223d3740883dba75d96` | 2026-11-29 | agr-ima: restore U8E compatibility and correct U8F control |
| `fe59a98330afc675438466ac064dc7c44b3f1949` | 2026-11-29 | agr-ima(r14-09u10k): turnover bound and retained-pair invariant |
| `387538a8af087adb04efa4b46219d7c55f266303` | 2026-11-29 | agr-ima(r14-09u10j): ordered close-only regeneration frontier |
| `2f3ea9c8d7911e835995cdb2cc32c4e108fc3520` | 2026-11-29 | agr-ima(r14-09u10i): exact structural two-sided frontier |
| `84837b62f8ddf811f86594512af7df150d4faddf` | 2026-11-29 | agr-ima(r14-09u10h): bounded causal adaptive harvest minimax |
| `e16566b1d8d4ee63d3575202d5001f641b6f391a` | 2026-11-29 | agr-ima(r14-09u10g): sequential harvest finite outcome certificate |
| `0884330c74306986e42cb499c05410fecdc420e5` | 2026-11-29 | agr-ima(r14-09u10f): wider-stop closed-form asymmetric benchmark |
| `c4b88313636a775726a2af01f0a4cfd80e0f1fba` | 2026-11-29 | agr-ima(r14-09u10e): asymmetric funded reduction after failed harvest |
| `8a3ca5081bf5a47854c74e458b5ecc5cc0d201dd` | 2026-11-29 | agr-ima(r14-09u10d): conditional flat-to-flat retention regeneration |
| `2e7dc39a4055a3be79ef912c168f4ce880f0ebf5` | 2026-11-29 | agr-ima(r14-09u10c): joint funded main reduction and harvest frontier |
| `384331c66ca205244ef1f7e3492d4610f94ecd8d` | 2026-11-29 | agr-ima(r14-09u10b): adaptive harvest safe lot frontier and disable action |
| `8f0eb5f43f362e7105520d6a0984f9c1d17dad8f` | 2026-11-29 | agr-ima(r14-09u10a): conditional hybrid harvest funding benchmark |
| `c7e9c35fcd70834ff156e87f8b182a5c8acfa25a` | 2026-11-29 | agr-ima(r14-09u9e): exact relaxed adaptive net dynamic program |
| `c699afc350d6047599a7a961e50b33bf1060bdfa` | 2026-11-29 | agr-ima(r14-09u9d): paired expansion money and BE feasibility bounds |
| `aa13d18e36e1b1fbda2c4f63841abb91429a478a` | 2026-11-29 | agr-ima(r14-09u9c): delayed expansion geometry and adverse branch counterexample |
| `3332b45739c9f0765724061d384255b1a3934d43` | 2026-11-29 | agr-ima(r14-09u9b): retained-entry conditional regeneration cycle |
| `725460008fbca8eb7f8fcb69685e7e17637bdc94` | 2026-11-29 | agr-ima(r14-09u9a): exact close-only structural reversal frontier |
| `c15d07e1932292acf10c26a10a3e36775b2f7a0d` | 2026-11-29 | agr-ima(r14-09u8f): bidirectional first-hit minimax and full-block counterexample |
| `a0ac3d3c09c2421b00308b958e200f6bef938c4d` | 2026-11-29 | agr-ima(r14-09u8e): adaptive harvest admission with hold and exact risk bounds |
| `205f0a459a4d07ae1330f3c1e8429b85c2c1ab08` | 2026-11-29 | agr-ima(r14-09u8d): protected harvest and prefix BE bound |
| `7d725a34b475236eb97b923619697a2eecec16e2` | 2026-11-29 | agr-ima(r14-09u8c): conditional causal internal excursion harvest |
| `8a4dd6757fb0b0df02db0e78d569083149d55d52` | 2026-11-29 | agr-ima(r14-09u8b): hybrid adverse horizon lower bound and reset benchmark |
| `7b389ef727d350351644d8ec5720db961ff33c67` | 2026-11-29 | agr-ima(r14-09u8a): exact dynamic protection frontier |
| `bc6329602666ce1ebc436517c550e151d5d9df6e` | 2026-11-29 | agr-ima(r14-09u7e): analytic drift ratio optimum and full adverse obstruction |
| `32c2b138b7e78e35d2b5ae777e4b936ae9316ba7` | 2026-11-29 | agr-ima(r14-09u7d): causal first-hit hybrid funding invariant |
| `a2b13da83b136a84ab5bf55e57c48630f4c751f8` | 2026-11-29 | agr-ima(r14-09u7c): conditional geometric regeneration benchmark |
| `2569f76a01ec99d34b1622a87bd020bd8cf888dc` | 2026-11-29 | agr-ima(r14-09u7b): matched epoch funding and gross cost bound |
| `f180dace2685c8869db4f01338c329e6b742faa5` | 2026-11-29 | agr-ima(r14-09u7a): optimal single-leg epoch restart and funding bounds |
| `80d0d3eff8c2d6b0c8d303db9bf2ce57ca3f250c` | 2026-11-29 | agr-ima(r14-09u6c): exact relaxed dynamic net optimum and adverse event bound |
| `077a55c0adddbde0b0e86a5c74934f26180622da` | 2026-11-29 | agr-ima(r14-09u6b): position independent adverse reversal turnover bound |
| `88ff8f9f3a91a9a28a8ba40f61e044c28eff03a9` | 2026-11-29 | agr-ima(r14-09u6a): bounded outward excursion recurrent certificate |
| `841e86ede6de5040860e3c2c0b1c96d3751b7036` | 2026-11-29 | agr-ima(r14-09u5): constructive conditional infinite wall reversal cycle |
| `b1b9c110f25da6359ed383ec9dfab898c7cddf7c` | 2026-11-29 | agr-ima(r14-09u4): normalized regeneration benchmark and funding bounds |
| `7024a24d987d687c675372cf353f73bbf5c1ea85` | 2026-11-29 | agr-ima(r14-09u3): funded neutral exit and directional funding regions |
| `1662464d8620f699d2f04a8d61493fe91e97cfcb` | 2026-11-29 | agr-ima(r14-09u2): neutral waiting invariant and strict reactivation threshold |
| `95324f09a47e3034afca3ceaee3cf4f06a8748a5` | 2026-11-29 | agr-ima(r14-09u1): adverse variation bound and absolute corridor distinction |
| `803bf922add32fa9810cace4517f0afe257e2c4b` | 2026-11-29 | agr-ima(r14-09u): prioritize infinite self-financing and exact recurrent viability criterion |
| `c75577c5334d2c3540824d9e7d15294717a32a3f` | 2026-11-29 | agr-ima(r14-09a8): causal geometry creation and direct harvest dominance |
| `336a90a238f2ac1da6a3894a2296041db839b2ce` | 2026-11-29 | agr-ima(r14-09a7): exact five-leg matched reserve optimum |
| `9374e1895c5e2f8b7ca88be673007ded962435bb` | 2026-11-29 | agr-ima(r14-09a6): derive entry separation condition for neutral reserve |
| `ede68acbaa055963e646429ff6795fb9918f1b52` | 2026-11-29 | agr-ima(r14-09a5): prove preparation reserve tradeoff on adverse corridor |
| `4fc0f96eb8c555f6c4462f3f23ac1fd43fd9f327` | 2026-11-29 | agr-ima(r14-09a4): derive bounded causal graph from exact funding journal |
| `2af643b19de501a8a095216b76938f8ba0d2a289` | 2026-11-29 | agr-ima(r14-09a3): bounded causal reversal reachability and refusal obstruction |
| `4d8ed79d3f59726f2c0750cf3dfee8ddaa509902` | 2026-11-29 | agr-ima(r14-09a2): derive deficit-first crossing buffer and flat-prefix obstruction |
| `9f200f791e32063bcf5c20f499f2466d26b7bd9d` | 2026-11-29 | agr-ima(r14-09a): expose partial-fill crossing obstruction and explicit failure outcomes |
| `1c754324fe7e69b4cd24a7829293e782f6805001` | 2026-11-29 | agr-ima(r14-08): audit certificates and add an independent cash-flow oracle |
| `4fadac69a47925110af3f065fa5f34003aa6e31e` | 2026-11-29 | agr-ima(r14-07): compare eight mechanism families on a common funded corridor |
| `1c7e861dd718051953ac8a68519834df09ff233d` | 2026-11-29 | agr-ima(r14-06b): prove causal infinite-horizon bounds and a viable price class |
| `a28529a841d632822a45039e1b22cc04142fda7d` | 2026-11-29 | agr-ima(r14-06a): solve finite causal minimax and certify a control domain |
| `4e4eb57452de61672a2162a3e6f65febaca7eca9` | 2026-11-29 | agr-ima(r14-05d): bound and enumerate profit budget allocations |
| `2cb17e51ed3369ce2f91e36989d127f55ad55c9e` | 2026-11-29 | agr-ima(r14-05c): couple grid reversal marks and verified routes |
| `faf2c77d9ff27ce43863a6488e7793f0abdbe3f6` | 2026-11-29 | agr-ima(r14-05b): enumerate verified reversal routes on the lot grid |
| `2da5d0f424b2f59c2a906e2a45a593e1c029bf76` | 2026-11-29 | agr-ima(r14-05a): audit and journal verified funding sources |
| `f7addb50d48f0f7eba21deb2b4add54efaac827b` | 2026-11-29 | agr-ima(r14-04): conditional funding credits and aggregate recovery invariant |
| `48f0322caf227d8db8d9304256a021f7f3c66a15` | 2026-11-29 | agr-ima(r14-03): introduce separate causal reversal geometry policies |
| `0acd4cdd3ed2f9a9b65a6d94306ec8fd954b7db2` | 2026-11-29 | agr-ima(r14-02): separate basket and aggregate recovery in exact ledger |
| `bfad86adc6e743fcb65b0a535dfc35adfdc3778f` | 2026-11-29 | agr-ima(r14-01): record approved adaptive recovery research contract |
| `a55cecb88316c2872cb5f9a6dd3b710df7daf37a` | 2026-11-29 | agr-ima(r13-02): add exact 300-point adverse BE bound and geometry guards |
| `a0d39f0bdf2953b1caa1f5bcc83155ea950fa0ff` | 2026-11-29 | agr-ima(r13-01): integrate genesis, execution reconciliation and recorded reversal |
| `0846308b65a74025ab98e181a5b217a0bf08dc0b` | 2026-11-28 | agr-ima(r12-04): document finite graph proof and resource boundaries |
| `4002b829ef3f26a49d4059ddca7ffeab18ad72e0` | 2026-11-28 | agr-ima(r12-04): add bounded graph and quantifier regressions |
| `715ad59a76db5d3397ccd5b6374da89d3a0600d0` | 2026-11-28 | agr-ima(r12-04): bounded explicit finite graph without iterator consumption |
| `1858d93bf3281938a6aaab06e8881277aee0717e` | 2026-11-28 | agr-ima(r12-03): document phase policy assumptions and proof limits |
| `79f05e41748b40f3e395f4370aeb999151bad966` | 2026-11-28 | agr-ima(r12-03): test flat exception and intermediate risk limits |
| `03a44acbc283ff01c55a4e8797b73aaa8da01135` | 2026-11-28 | agr-ima(r12-03): explicit full reversal snapshot policy and diagnostic union |
| `7b4788e3bc5f98e55df9da691da24d755e7b5ccc` | 2026-11-28 | agr-ima(r12-02): record execution identity proof and trust boundaries |
| `c49ee5fa5634171aad2f8f5e4eada68c83cb78fc` | 2026-11-28 | agr-ima(r12-02): add execution bijection and monetary regressions |
| `5fc5307ca6b4aea3ad34c49b54a43d5ddf99fd01` | 2026-11-28 | agr-ima(r12-02): reconcile journal against canonical execution manifest |
| `32a38f11f34b04d59486d56e68ec8e0f8cc4f074` | 2026-11-28 | agr-ima(r12-01): document conditional provenance proof and limits |
| `b3f13c16b3d889105cc0ad732aa7a9752ea3090c` | 2026-11-28 | agr-ima(r12-01): add genesis provenance and tampering regressions |
| `809d7273fb24e984745ac370073c85062781f530` | 2026-11-28 | agr-ima(r12-01): reconstruct checkpoints from explicit flat epoch genesis |
| `2ee9d059d7abf708b8b7ce63b82abdb301f75528` | 2026-11-28 | agr-ima(r12-00): record import correction and regression boundary |
| `9768964764520e1f0e8406588213d432aa1f08fc` | 2026-11-28 | agr-ima(r12-00): add isolated namespace integration regressions |
| `3697be976b7a12f7b78ab1249d20a4179892a78d` | 2026-11-28 | agr-ima(r12-00): align phase ledger imports within each namespace |
| `4bff6abd02deb451ec000e8ab0da005769ea62dd` | 2026-11-28 | agr-ima(r11-09-supplement): publish independent audit |
| `9828828cd6ab09ac0521c3ffa63d3f7adeaf756c` | 2026-11-28 | agr-ima(r11-12): publish independent audit |
| `6c92a0d8b47fac9679f3fcbb9d760b89002c7b97` | 2026-11-28 | agr-ima(r11-11): publish independent audit |
| `eeb45d0659efd9415ffd549868ddc4e486736a87` | 2026-11-28 | agr-ima(r11-10): publish independent audit |
| `c146a900237858f25ae61f884748bb30c10bce5a` | 2026-11-28 | agr-ima(r11-09): publish independent audit |
| `be7c9dec005435562fdb4123c39d8cbf86b8c562` | 2026-11-28 | agr-ima(r11-08): publish independent audit |
| `50cc397d49a2f800d896d7c0a5efa68585b1c06a` | 2026-11-28 | agr-ima(r11-07): publish independent audit |
| `fc53ce49e68a0f7bbc3d58305be32df5479b109e` | 2026-11-28 | agr-ima(r11-06): publish independent audit |
| `e49b794139a89253d67f7b4a650f37547c59ce42` | 2026-11-28 | agr-ima(r11-05): publish independent audit |
| `02c1761a7c4ff10b5483b6fc6c255255864379f0` | 2026-11-28 | agr-ima(r11-04): publish independent audit |
| `df5f574e63f17fe6b4da4fd8c0e1f8a3632e3990` | 2026-11-28 | agr-ima(r11-03): publish independent audit |
| `6871b02c52877f02d8ad56104ddddbc7d5ccccb1` | 2026-11-28 | agr-ima(r11-02): publish independent audit |
| `76513a691ca994f2dcb16ca39e5dd0165639cda8` | 2026-11-28 | agr-ima(r11-01): publish independent audit |
| `7514a446acfbc61d4e86bb02342edd12c74e1d7e` | 2026-11-28 | agr-ima(r11-00): publish independent audit |
| `19f28dcb8b3d485b7470d2e87d4bed59e33445e8` | 2026-11-28 | agr-ima(r10-04): document conditional certificate proof and limitations |
| `2f93c1d46da90b70b5c99a86b8ae449379390f76` | 2026-11-28 | agr-ima(r10-04): add forged-state and intermediate-risk regressions |
| `57b3bd389fab99a8d261d1b24d534c931dff006d` | 2026-11-28 | agr-ima(r10-04): certify derived event snapshots without safety promotion |
| `6b2ac5262dfd8e145ed0d24fd45c253b06ea9a8b` | 2026-11-28 | agr-ima(r10-02-03): document replay proof and trust boundaries |
| `7b2b75bbaee99cea1e6a8d8cbff81c12089d9ca5` | 2026-11-28 | agr-ima(r10-02-03): add identity and monetary replay regressions |
| `b2077aa4748c247e21cda0c68e7b8b2f7b805920` | 2026-11-28 | agr-ima(r10-02-03): add immutable identity-aware monetary replay |
| `385cfa335e02afb3380dbd92978920e8701f44a3` | 2026-11-28 | agr-ima(r10-00-01): record corrective baseline and remaining gates |
| `11bf769284ecad9f8e499cec0fadbea9558db230` | 2026-11-28 | agr-ima(r10-01): add corrective graph regression cases |
| `7a8a4a3ceb14a86f46a72af4a7a7612b58d6cd09` | 2026-11-28 | agr-ima(r10-01): freeze finite outcomes and eliminate vacuous actions |
| `486baf7031567baba5db673b15ad92b4aa965ee5` | 2026-11-28 | agr-ima(fia-12): publish audit evidence |
| `ec4f1e73b6e11c83c5835a613e44d5d8490f5f0b` | 2026-11-28 | agr-ima(fia-11): publish audit evidence |
| `c2bf2b3d19a6be3c3b3acaee0b7fdab1e9eaf3e9` | 2026-11-28 | agr-ima(fia-10): publish audit evidence |
| `e4c067ccfd4e240856fc3d0e5cd155d828276f0e` | 2026-11-28 | agr-ima(fia-09): publish audit evidence |
| `68a94cbb22b178e208a2781a6020139a612532dd` | 2026-11-28 | agr-ima(fia-08): publish audit evidence |
| `5bf6bcb0f29e815f294f71e060aaecabc3ae4bb2` | 2026-11-28 | agr-ima(fia-07): publish audit evidence |
| `fe76c4ceb9f4a60a45e3b37e31bcb2ac482899bd` | 2026-11-28 | agr-ima(fia-06): publish audit evidence |
| `ef243d003c7631f422df452c4dce43d12b3c3759` | 2026-11-28 | agr-ima(fia-05): publish audit evidence |
| `ecc0d7b3e0e162e86185b2665b178d145259324b` | 2026-11-28 | agr-ima(fia-04): publish audit evidence |
| `f4135c306c9a2628a358365cf33d508c72e57080` | 2026-11-28 | agr-ima(fia-03): publish audit evidence |
| `61c4aa0ad3531f423c24ad460e19a2b468f8cfe9` | 2026-11-28 | agr-ima(fia-02): publish audit evidence |
| `df97dfffe18af9d86a028ebfb3cc457e98e89e01` | 2026-11-28 | agr-ima(fia-01): publish audit evidence |
| `be3f7739f46b4ed91fb434eb0a96df16b5e4af09` | 2026-11-28 | agr-ima(fia-00): publish audit evidence |
| `241ee6337b751ba2027f199e2da665acad5760a3` | 2026-11-28 | agr-ima(r9-gro-05): add ledger and phase regression controls |
| `81839b22ad1725e958e63116af86d4d6742ce7c7` | 2026-11-28 | agr-ima(r9-gro-05): add fail-closed declared phase snapshot certificate |
| `757d572370eccd5deaa05fa3b3912cb498912948` | 2026-11-28 | agr-ima(r9-gro-04): implement immutable exact position ledger |
| `022a00432095fef55f141574e5657d80a27b0475` | 2026-11-28 | agr-ima(r9-gro-03): implement exact Pareto route labels |
| `959a75a49fd7577166f471f39301e2c45be93f8c` | 2026-11-28 | agr-ima(r9-gro-02): add independent exhaustive small-grid oracle |
| `6ff55ca2cb808a451367a748eaa1d43253d78e95` | 2026-11-28 | agr-ima(r9-gro-01): implement exact restricted grid route search |
| `0ef2d457638e5a49e5a3259e8f83b01cb630f1f7` | 2026-11-28 | agr-ima(r9-gro-00): prove grid reversal and gross-cap obstruction |
| `22083a321a87ae954fe78d633f2994b16e0451dc` | 2026-11-28 | agr-ima(r8-gvc-05): publish final verdict and next research contract |
| `012e2579d88a303a28b56dfc544bf5d7acd5b666` | 2026-11-28 | agr-ima(r8-gvc-04): prove causal adverse-path obstruction on discrete game |
| `4f37b6d29baa2649bb8c7c776ebe5446aa617fa4` | 2026-11-28 | agr-ima(r8-gvc-03): formalize robust phase-aware viability and progress |
| `6a6f9e872d2516fecb8b93a63bb74cd9e4e847e8` | 2026-11-28 | agr-ima(r8-gvc-02): normalize W and IR-LG tariffs and retained routes |
| `2054901c73924531b6b8870e7dd174e276f1b0b0` | 2026-11-28 | agr-ima(r8-gvc-01): derive liquidation ledger and compression identities |
| `dd2a3006863bd4ded120c8cc8266e22890f3b6ed` | 2026-11-28 | agr-ima(r8-gvc-00): record remote execution gate |
| `fdf1880e0bcb9740164bcd5d964f2782ea40d81e` | 2026-11-28 | agr-ima(r7-14): final independent verdict |
| `044b210679eeebb1528788de645a98be3258ca25` | 2026-11-28 | agr-ima(r7-13): register confirmed defects and scoped corrections |
| `57132faaf2ff4597fbd122a08cc53894af64f3e0` | 2026-11-28 | agr-ima(r7-12): publish independent exhaustive oracle and execution status |
| `8c86b8e1576dddb5f5042e6f9ded1b82df66815c` | 2026-11-28 | agr-ima(r7-11): compare architectures under explicit common assumptions |
| `150aa6cc7c7c90edbf3cc6a70bee627e20756d19` | 2026-11-28 | agr-ima(r7-10): prove economic floors and separate execution dependencies |
| `9d24d23b3c420fa2dd0cfc3aa8e0e5ae380620c6` | 2026-11-28 | agr-ima(r7-09): implement iterative multiobjective finite graph optimizer |
| `b43b5731cca84e8ecb37cbc99b1a878ae8d46d52` | 2026-11-28 | agr-ima(r7-08): prove alternative causal architectures and robust threshold |
| `847c27b27507fcff15cf018228d808e5902fd484` | 2026-11-28 | agr-ima(r7-07): publish thirty falsification scenarios |
| `42fbfcab85f085f645ef932beaeee4f0bd225d17` | 2026-11-28 | agr-ima(r7-06): audit discrete API and separate outcome semantics |
| `35e5cbdf18f6549d38d290c96bfc7b24d403b56f` | 2026-11-28 | agr-ima(r7-05): prove sharp strict-token horizon |
| `a3b98d9a012888bcbd9513bcbc9d8d8e8404ca28` | 2026-11-28 | agr-ima(r7-04): audit E and mixed E-plus contraction |
| `5cb0c99850abcb689d4ed4dcfa87540e4ed04b60` | 2026-11-28 | agr-ima(r7-03): rederive B and D with physical continuation |
| `b171e13b79297c007c56fcad867384a05548a880` | 2026-11-28 | agr-ima(r7-02): derive a once-only liquidation ledger |
| `751c908d93013faef8de1fc065263fa5260255d4` | 2026-11-28 | agr-ima(r7-01): audit state and money definitions |
| `461af21e507782bbc27a48cc0d99ffa88771684a` | 2026-11-28 | agr-ima(r7-00): baseline and independent scope |
| `9485737caaf5daa706a0cb00fd459bd156fc9c1c` | 2026-11-28 | agr-ima(r6-irb-09): publish final mathematical verdict and grid controls |
| `5d2e5ceddf763344842cc97f014456501a5200e4` | 2026-11-28 | agr-ima(r6-irb-08): add exact rational finite-horizon reference kernel |
| `6768f2d9af883eb00c6e10774960fa3678ab395d` | 2026-11-28 | agr-ima(r6-irb-07): derive adaptive geometry frontier and causal horizon kernel |
| `066a343c02d94bb3812ba1bce40f9697f98a7391` | 2026-11-28 | agr-ima(r6-irb-06): prove mixed-path turnover bound and strict-loss counterexamples |
| `1e6f90644143f0063fc24372103a95808a7b2d1a` | 2026-11-28 | agr-ima(r6-irb-05): derive partial recovery contraction and variable-distance fallback |
| `7960491afb57884f850cd1adcdf7fde2480ef3f0` | 2026-11-28 | agr-ima(r6-irb-04): derive exact reactivation budget and finite horizon |
| `1c09ec367b1a3453132336f73d2dd07404cd58c9` | 2026-11-28 | agr-ima(r6-irb-03): formalize conditional repeated-reactivation turnover obstruction |
| `8b4a47a3247ee9b976e522a29a06793447d36875` | 2026-11-28 | agr-ima(r6-irb-02): derive causal risk-token reactivation and exact feasibility |
| `5d2c7137d18fe26ee64ba716a9ced1801a6e9d81` | 2026-11-28 | agr-ima(r6-irb-01): prove exposure integral and recovery distance tradeoff |
| `63471e70127d97c88127232b45fae87037219923` | 2026-11-28 | agr-ima(r6-irb-00): derive limit anchor and liquidation-aware B contract |
| `124240ec69f90291d45f3fd90077473672fffdce` | 2026-11-28 | agr-ima(r5-agf-22): publish independent AGF verdict and research contract |
| `19bd006da2d464c27d731fc33ffc309ea595de8f` | 2026-11-28 | agr-ima(r5-agf-21): publish independent controller design recommendations |
| `d0751241032439779726af079f9c8e2331bbfae4` | 2026-11-28 | agr-ima(r5-agf-20): compare six market classes without conflating assumptions |
| `dd235f22287ef6182b69f1dd58a0c2f6697c4bf7` | 2026-11-28 | agr-ima(r5-agf-19): publish independent control and counterexample regressions |
| `e1541c3c8569795e775ab6207be42cdd9bb85944` | 2026-11-28 | agr-ima(r5-agf-18): implement cost-aware hybrid Pareto reference |
| `7658ea2ece401f30116fa6fa450d7dae61aaaa9c` | 2026-11-28 | agr-ima(r5-agf-17): prove three distinct counterfactual controllers |
| `201526baf84ab72df23422bf25282c6af89c5d88` | 2026-11-28 | agr-ima(r5-agf-16): publish exact formulas and twenty-step control tables |
| `4c652e88c9bf3eea462c4b0fc009f1fb315f5b1d` | 2026-11-28 | agr-ima(r5-agf-15): derive robust adverse and favorable guarantees |
| `e0975db84411d56086d47ea7a273c2a70a5240e1` | 2026-11-28 | agr-ima(r5-agf-14): implement greatest causal viability fixed point |
| `e2fc14103cc89e9409c7f5fdf9d125b11f12bde5` | 2026-11-28 | agr-ima(r5-agf-13): derive multilevel recovery and finite path metrics |
| `044c4b947c49f951fa5f82947dc1b9c4be54340b` | 2026-11-28 | agr-ima(r5-agf-12): derive no-double-count realized funding certificates |
| `52ce43b3e473789f796f9193c509d9bc4e04e4ee` | 2026-11-28 | agr-ima(r5-agf-11): audit nonlinear geometry and round-trip paths |
| `87006d42a58281920a26aeb89a21d11516e58e2c` | 2026-11-28 | agr-ima(r5-agf-10): implement causal exposure path valuation |
| `930bd1b5d5f2c0a9f4163fa4eb4cdab59ce3132c` | 2026-11-28 | agr-ima(r5-agf-09): separate optional reversal from passive observation |
| `8bb3ebf979cdfe3389911ea4b8c88814ff49802c` | 2026-11-28 | agr-ima(r5-agf-08): prove minimum turnover and carry entries |
| `c8a53c1c035efdea527cc00301c970020ade2a22` | 2026-11-28 | agr-ima(r5-agf-07): derive operation, turnover and carry cost floors |
| `ec716dfb211b47e6bd28e140a3d8010eb69c70a7` | 2026-11-28 | agr-ima(r5-agf-06): separate finite price variation and non-Zeno time |
| `4df10ef4e5b4ca19d44d69dfaed23c8b9fd1a484` | 2026-11-28 | agr-ima(r5-agf-05): prove alternating and optional anchor geometry |
| `e8ffbaa54c5c9ada00adff70ad3b2fb0a003be5e` | 2026-11-28 | agr-ima(r5-agf-04): compare five exact budget decay laws |
| `d845dd7b03e9cb9fb1e94b09b0ff0a045b4da6a7` | 2026-11-28 | agr-ima(r5-agf-03): implement strict exposure frontier and target bounds |
| `950613d64c344b76c68ca653f575de41bd0e4d66` | 2026-11-28 | agr-ima(r5-agf-02): separate eleven infinite recovery objectives |
| `f08a4c11bd1dc1beca5abba61a0074e61a9f9620` | 2026-11-28 | agr-ima(r5-agf-01): derive monetary identities and CBE conditions |
| `b2e32c3f8600ebe13a0f3d27529849b339b76df3` | 2026-11-28 | agr-ima(r5-agf-00): verify research baseline and evidence boundaries |
| `0d673cda76c5e9ad728309586e6276a9bd3e4a8d` | 2026-11-28 | agr-ima(r4-irb-18): publish discrete recovery verdict and traceability |
| `976d19552172a7d0638360ffd74714f70bab70af` | 2026-11-28 | agr-ima(r4-irb-17): compare routes and publish conditional Pareto boundaries |
| `14e1ab823e55d8e278cad8a3c4280bacfb5916f7` | 2026-11-28 | agr-ima(r4-irb-16): publish independent IRB regression specifications |
| `6a6a955a6a0d264dd4ef00fea2111b0765e76b2f` | 2026-11-28 | agr-ima(r4-irb-15): publish exact discrete control cases |
| `a97aab77ebc7f92797a5a5db4151cd903879f1a0` | 2026-11-28 | agr-ima(r4-irb-14): compare discrete and partial recovery architectures |
| `d9e12517c67f2f8c28a65b97ba4f3165426f2dbb` | 2026-11-28 | agr-ima(r4-irb-09): implement no-double-count funding ledger |
| `bb7d8c5e4af377263d13e28a7e8e687850ce52dd` | 2026-11-28 | agr-ima(r4-irb-08): model residual positions and operation costs |
| `8e6d9269e631b661ca13aa19a87b4167587a6170` | 2026-11-28 | agr-ima(r4-irb-07): implement causal first-passage geometry |
| `ff6c24a7081c682b3ab5912f2bfc11c84883feef` | 2026-11-28 | agr-ima(r4-irb-06): implement adaptive exposure frontier |
| `73cfb39d95f0ee17f41a01fb976212e2e712ba1b` | 2026-11-28 | agr-ima(r4-irb-02-d04): reject binary float inputs in IR references |
| `cc0f96f1adaca1b01cb8238fd5976e8590daa2bc` | 2026-11-28 | agr-ima(r4-irb-02-d03): reject invalid viability depths |
| `6b16aa5bc114c87362594cf2e51846433fca259e` | 2026-11-28 | agr-ima(r4-irb-02-d02): preserve full lot search with external reachability |
| `9e9081d62ed0f50f153d79d1f45ee9a08ca46955` | 2026-11-28 | agr-ima(r4-irb-02-d01): reject fractional nominal lot quantities |
| `5c01843f325a99ffe553fda028f3c116461d39cc` | 2026-11-28 | agr-ima(r4-irb-13): derive bounded execution and monotonicity buffers |
| `605a5c90ee1310c76825e276bee482d5df13eeb6` | 2026-11-28 | agr-ima(r4-irb-12): implement finite causal viability and terminal semantics |
| `87be318015cdb8e993660291b6ee25cf20e8e36f` | 2026-11-28 | agr-ima(r4-irb-11): derive finite multistep recovery certificate |
| `3b393ad6df96988fec54e008b70aa915c8be1131` | 2026-11-28 | agr-ima(r4-irb-10): derive and implement interphase money certificate |
| `440e3202eaa559bb290d4d07c4280f1f22275ca2` | 2026-11-28 | agr-ima(r4-irb-05): implement exact loss constrained survival recursion |
| `0c1208c20827a2b449ba7e1bc12b5a7ce04b2ff7` | 2026-11-28 | agr-ima(r4-irb-04): implement exact minimum loss and breakpoints |
| `b72ceebc37d9a31836ec9a1b3e68b408c5c8f6de` | 2026-11-28 | agr-ima(r4-irb-03): define exact grid geometry and recovery rounding |
| `0086e6c2f89508e92e95c7ea22b0769f0786a7a5` | 2026-11-28 | agr-ima(r4-irb-02): record exact counterexamples in IR research modules |
| `aee7873af92da6960bfefae2ab47a3b096b4b168` | 2026-11-28 | agr-ima(r4-irb-01): independently derive and scope IR-L |
| `ac6c92f561d5ad6759b82d7c0731db0044900dfe` | 2026-11-28 | agr-ima(r4-irb-00): verify published IR and historical baseline |
| `8b5f9fa73841255d404848812d1f69dd5bee31d3` | 2026-11-28 | agr-ima(r4-ir-16): publish proof register and research verdict |
| `872179c5e9cbb38d15124d8f37a07418586b06dc` | 2026-11-28 | agr-ima(r4-ir-15): compare normative and counterfactual mechanisms |
| `e5bfe08c0654c8d1c6226ae6f9beee1ce63c7a65` | 2026-11-28 | agr-ima(r4-ir-14): publish independent research regressions and execution evidence |
| `f33568eb6b803c8bd7a60161380bc918bb45d32e` | 2026-11-28 | agr-ima(r4-ir-13): identify inclusion-minimal assumptions |
| `80233ccaa2f22e834c4ff577ac03a4724c06b3ce` | 2026-11-28 | agr-ima(r4-ir-12): compare counterfactual architecture families |
| `d658ba38121b058badf1908126a9406b86c03804` | 2026-11-28 | agr-ima(r4-ir-11): prove causal viability and construct summable active risk |
| `dd9392e20fb2ce257ebbe85c06e81bdeb12d3f06` | 2026-11-28 | agr-ima(r4-ir-10): implement exact nominal feasibility and Pareto reference |
| `939addfb1200f31d2601e64c30a5c64ac84c091b` | 2026-11-28 | agr-ima(r4-ir-09): derive strict dynamic break-even certificates |
| `ecd27ec6ef016c58919a545bebffe9d1cb278b01` | 2026-11-28 | agr-ima(r4-ir-08): compare partial closes and reversal routes |
| `46ef1a568a195c5aa0ad6cc8c289c523cb9f14ff` | 2026-11-28 | agr-ima(r4-ir-07): establish real funding invariants |
| `02ce5701d7ab485a51f2df54c4b1b1433a811a5e` | 2026-11-28 | agr-ima(r4-ir-06): prove recovery potential bounds |
| `a7c299470d69098ba5b810269387f9c99b288bc7` | 2026-11-28 | agr-ima(r4-ir-05): analyze net and gross independently |
| `772d21705ec537abcc9bd29b63227b10cece7938` | 2026-11-28 | agr-ima(r4-ir-04): compare dynamic reversal distances |
| `f479f06d181405b7fa706a534ec011e889ca3e57` | 2026-11-28 | agr-ima(r4-ir-03): derive asymmetric first-passage feasibility |
| `3e94df5160f31c75a8a7fadd5291c9a4a5bbe975` | 2026-11-28 | agr-ima(r4-ir-02): prove loss floors and recovery obstructions |
| `a4d749816c86f71acbcf08203a969082fe9feaea` | 2026-11-28 | agr-ima(r4-ir-01): verify baseline and define recovery objectives |
| `fe58d169816a92e571c96b85f92725f10b34c223` | 2026-11-28 | agr-ima(r4-ir-00): derive bounded infinite risk and conditional recovery contract |
| `70eb1b30d974a96a317b392ffc41da3443423472` | 2026-11-28 | agr-ima(r4-01): formalize causal Bellman objectives and terminal semantics |
| `443b2da03c1906c07283cbab930262df5c35ae07` | 2026-11-28 | agr-ima(r4-00): derive exact nominal adverse viability bound |
| `77627c8f2b198d3198d8b5deaf8b15fa222035f4` | 2026-11-28 | agr-ima(r3b-17): publish independent verification and r4 readiness |
| `241d8f82041a91cc5d78467af0626fc8e2728a0f` | 2026-11-28 | agr-ima(r3b-16): bound sum of embedded execution attribution |
| `0c19656de10e28c1d34f3841b26f90cd6d94a4f3` | 2026-11-28 | agr-ima(r3b-15): publish independent regression suite |
| `7d285117068d2f9b0283a0deab737e73c56c5e43` | 2026-11-28 | agr-ima(r3b-14): investigate internal funding candidates |
| `b393fe38d304d051acea6b88f68f6ba77d9da0ac` | 2026-11-28 | agr-ima(r3b-13): rederive infinite adverse loss theorem |
| `0ee5e4563beb9d8af019f9e02ad8feda316226a1` | 2026-11-28 | agr-ima(r3b-12): derive conditional Markov sufficiency |
| `591c0b773de44670bb9c0849c11dcfae413d4d50` | 2026-11-28 | agr-ima(r3b-11): audit observed drawdown and state identities |
| `adad0350d42a67c82cbee8d60af63bd5b101a6d4` | 2026-11-28 | agr-ima(r3b-10): reconcile nominal and event windows |
| `50d6187d211693ae4dca40123cee898bfe207557` | 2026-11-28 | agr-ima(r3b-09): certify exact break even boundaries |
| `b926aad5f340991c8b66774ccd79d19cd574c10e` | 2026-11-28 | agr-ima(r3b-08): prove discrete lot bounds and dominance |
| `44996f606245dcaef67b6bd0aa6f395f1fbb628f` | 2026-11-28 | agr-ima(r3b-07): derive unpaired exposure geometry |
| `d57a8d99e5466f028928992566792ab98d684488` | 2026-11-28 | agr-ima(r3b-06): audit seven reversal phases |
| `fb57a6898c400c87fdc7850d229b1b14d9528369` | 2026-11-28 | agr-ima(r3b-05): derive expense lifecycle invariants |
| `676a66fd2f2a2bbe5891d5d959bfc81bcb0f1a24` | 2026-11-28 | agr-ima(r3b-04): audit capital provenance and reset attempts |
| `b20b23feec467bc28fceefe86ca0868c600c0ce2` | 2026-11-28 | agr-ima(r3b-03): document execution attribution counterexample |
| `997219840718c6daf74b795570905f4fb4c64ae7` | 2026-11-28 | agr-ima(r3b-02): audit prior defect corrections |
| `7302f3b1e309cede5290619078828799b084e898` | 2026-11-28 | agr-ima(r3b-01): derive independent monetary identities |
| `f92451ffdb5b0af1075e86fb5489a876fa41ffb9` | 2026-11-28 | agr-ima(r3b-00): verify published R3A baseline |
| `22316d2cdff2cb4e3dcc39257d1a2730a5b18830` | 2026-11-28 | agr-ima(r3a-07): publish independent correction audit and r4 readiness verdict |
| `61e914993b8eac60918abf77bb898ed876d135ad` | 2026-11-28 | agr-ima(r3a-06): add independent event and conservation regression coverage |
| `775a31f794eb30a640ffb124c71a0aa430c64d9b` | 2026-11-28 | agr-ima(r3a-05): reconcile nominal cost boundaries with event accounting |
| `386fe60a1807bbf8a6a3a3bbadb77ba6193c53ab` | 2026-11-28 | agr-ima(r3a-04): separate reachable outcomes from explicit stress policies |
| `259d60edceb3182713d2bd92a8a924ed1cd7f035` | 2026-11-28 | agr-ima(r3a-03): enforce event-derived capital conservation and provenance |
| `d951f7fc6f28ad0581f1d6b40ac2fbd75cf845f2` | 2026-11-28 | agr-ima(r3a-02): enforce replayable expense lifecycle and ownership invariants |
| `baf495456c2863cc1bbe78b2f47d1e4233365904` | 2026-11-28 | agr-ima(r3a-01): define capital provenance and expense lifecycle contract |
| `bd36c2f3014f146fbb50cf1e6935ceb12bdd9913` | 2026-11-28 | agr-ima(r3a-00): register independent monetary audit and correction gates |
| `87c980fcf7fa1b7aedf5a85771217c592581a3e8` | 2026-11-28 | agr-ima(r3-19): publish final mathematical audit and readiness verdict |
| `7385f12aeffb1e0bc8dc447242126296cd5a36eb` | 2026-11-28 | agr-ima(r3-18): prepare causal full-state viability interface |
| `8cc1eba25d5c676a7a797692735d6d177ca605ce` | 2026-11-28 | agr-ima(r3-17): establish structural financing research foundation |
| `6d289bffca59a1ffad300b2ac9a5295f07bf9406` | 2026-11-28 | agr-ima(r3-16): record honest execution and static verification status |
| `c816d28cb4ccc9dcb3808be044203b63fa6782f6` | 2026-11-28 | agr-ima(r3-15): add exhaustive independent regression specifications |
| `d8d5401a3aea06d9b75c93d6bcc1ad45e86f01ec` | 2026-11-28 | agr-ima(r3-14): publish independent monetary and geometric counterexamples |
| `b2a10525ee9296f707d974e928fd76ed8ef40d6d` | 2026-11-28 | agr-ima(r3-13): reconcile nominal branches with fixed geometry |
| `53a453cae1cab6e298bfea67e094c9b275ba2167` | 2026-11-28 | agr-ima(r3-12): implement explicit non-mutating eligibility guards |
| `ff04a6d4b30e5ed1e3d36d0b01f9b2c0d5e07f55` | 2026-11-28 | agr-ima(r3-11): implement full capital state and peak invariants |
| `e9f42a3b6cbed9a45338f0af961b6b5e8854f35a` | 2026-11-28 | agr-ima(r3-10): implement exact scoped break-even semantics |
| `5fc849391e7b9229f4a85d921dfac415d5baf5f8` | 2026-11-28 | agr-ima(r3-09): derive exact interphase exposure geometry |
| `f4e4ff7f2f936c93bb1ff02a89f5b249b5cbb708` | 2026-11-28 | agr-ima(r3-08): prove capital conservation across accounting events |
| `2e8d6687e90f012d65878cb06d60a1ea3fc38bc0` | 2026-11-28 | agr-ima(r3-07): formalize atomic mathematical reversal phases |
| `d5ecee2991b735fe638dbf61dc45f48233bace96` | 2026-11-28 | agr-ima(r3-06): enforce once-only cost attribution and reconciliation |
| `d343215cda8a052cf0848a5c4bc592d307f032f7` | 2026-11-28 | agr-ima(r3-05): implement conserved single-source capital ledger |
| `9e4c258ffa5810bbe73b7cf721534bb2a2b38265` | 2026-11-28 | agr-ima(r3-04): implement exact position valuation and independent reference |
| `1c6dbe54751a49839a2f9bb149b1e4225328ff5f` | 2026-11-28 | agr-ima(r3-03): prove complete lot geometry and scoped dominance |
| `f23959e299fbed57f393b1bbfe80ef9240f6197a` | 2026-11-28 | agr-ima(r3-02): implement exact numeric units and strict comparisons |
| `a5a9265b16a7edae6e4f5c1175c2f2ab916bf45e` | 2026-11-28 | agr-ima(r3-01): establish single-source mathematical architecture |
| `7be0d4248c73a7435b6e8931cf0e28ab7887049b` | 2026-11-28 | agr-ima(r3-00): verify normative baseline and requirements |
| `0e4a0d9caa766f7bb2e4d68b255c24c92dd357a2` | 2026-11-28 | agr-ima(r2a-11): publish reconciliation verdict and research readiness |
| `c178e20721b1be5ca3dcb04eb547a0f2c5600f7f` | 2026-11-28 | agr-ima(r2a-10): establish dependency matrix and r3 readiness gate |
| `5db2a730dacc644d00093224b0f8083021f7cb9b` | 2026-11-28 | agr-ima(r2a-09): establish assumption-scoped proof register |
| `ea1a7a40a1ad317f94297eb9a53feb199fb6b849` | 2026-11-28 | agr-ima(r2a-08): expand traceable defect register |
| `bd087b70a51e3f95ac0765c1088d55f2564d44a4` | 2026-11-28 | agr-ima(r2a-07): separate fixed geometry and counterfactual research models |
| `d34222229379635db914e2edefc521b52e14f029` | 2026-11-28 | agr-ima(r2a-06): formalize full capital state and drawdown semantics |
| `a7ed1fef03d15d8edab0acf78ee84d30e42acf69` | 2026-11-28 | agr-ima(r2a-05): establish execution-stage accounting and cost conservation |
| `35ebd2b0ea74159558709b67e614ad4085e4de16` | 2026-11-28 | agr-ima(r2a-04): separate strict break-even contracts and boundaries |
| `b41b78865090b32a395bbe01cf95146e50e4b32e` | 2026-11-28 | agr-ima(r2a-03): reconcile available independent audit originals |
| `7e536f24a5fcc8bf119063fcd2718c142c743661` | 2026-11-28 | agr-ima(r2a-02): record historical integrity and source verification |
| `014a2db88951582f1679f47a43134d7f06bb0c19` | 2026-11-28 | agr-ima(r2a-01): preserve available historical sources and provenance |
| `5e0a1d82a9eff099835cb42e2854907ef1852174` | 2026-11-28 | agr-ima(r2a-00): verify published baseline and audit scope |
| `b24f4654474f9d5efa23a10838809604684b6618` | 2026-11-28 | agr-ima(r2): reconcile independent audit and defect register |
| `762ec65fbb867e2f5fe27c1acb2d72ef61206c3a` | 2026-11-28 | agr-ima(r1): establish normative mathematical contracts |
| `7173fe767b620caf8ec4e9163c2ffd376b934c33` | 2026-11-28 | agr-ima(r0): initialize isolated github-only mathematics project |
