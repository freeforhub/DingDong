# 安全说明 · Security

## 私下报告

如果仓库的 **Security** 页面提供 **Report a vulnerability**，请优先使用该入口。若未开放，请在普通 Issue 中只请求私下联系方式，暂不披露漏洞细节。请勿上传真实登录文件、会话日志、完整环境变量、账号截图或包含个人路径的崩溃报告。

请提供应用版本、macOS 与 所选 CLI 版本、受影响的操作、预期结果和脱敏后的最小复现。可使用测试中的模拟 CLI 代替真实账号。

## 使用边界

- 仅使用来源可信的本机 CLI。应用会启动外部进程，并沿用 CLI 的登录状态。
- 配置中的消息以普通偏好设置保存，不适合存储秘密。临时目录和只读沙箱不能替代对消息内容的审查。
- 若看到异常发送，先关闭自动发送或退出应用，再核对当前账号和使用记录。若凭证已经公开，请在服务提供方处撤销或轮换它们。

## Reporting in English

Use **Security → Report a vulnerability** if available. Otherwise request a private contact in a public issue without disclosing details. Include versions, impact and a sanitized reproduction. Never post credentials, session files or personal account data.
