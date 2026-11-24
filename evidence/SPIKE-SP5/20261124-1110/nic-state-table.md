| # | Bước | Thao tác trước đó | carrier ens33 (SSH, sự thật) | readVariable runtimeConfig ethernet1.startConnected | ethernet1.connected | ethernet1.present | .vmx startConnected |
|---|---|---|---|---|---|---|---|
| 1 | 1.1 | connectNamedDevice | 1 | FALSE | (rỗng) | TRUE | FALSE |
| 2 | 1.1 | disconnectNamedDevice | 0 | FALSE | (rỗng) | TRUE | FALSE |
| 3 | 1.2 | connectNamedDevice | 1 | FALSE | (rỗng) | TRUE | FALSE |
| 4 | 1.2 | disconnectNamedDevice | 0 | FALSE | (rỗng) | TRUE | FALSE |
| 5 | 1.3 | connectNamedDevice | 1 | FALSE | (rỗng) | TRUE | FALSE |
| 6 | 1.3 | disconnectNamedDevice | 0 | FALSE | (rỗng) | TRUE | FALSE |
| 7 | 2 | connect (trước power cycle, .vmx FALSE) | 1 | FALSE | (rỗng) | TRUE | FALSE |
| 8 | 2 | stop soft → start (.vmx FALSE) — kỳ vọng carrier 0 | 0 | FALSE | (rỗng) | TRUE | FALSE |
| 9 | 3 | stop soft → start (.vmx TRUE) — kỳ vọng carrier 1 | 1 | TRUE | (rỗng) | TRUE | TRUE |
| 10 | 3 | sau 330 s quan sát | 1 | TRUE | (rỗng) | TRUE | TRUE |
| 11 | 4 | stop soft → start (.vmx FALSE, khôi phục) — kỳ vọng carrier 0 | 0 | FALSE | (rỗng) | TRUE | FALSE |
