abstract class Endpoints {
  static const authLogin = "/api/v1/auth/login";
  static const authRegister = "/api/v1/auth/register";
  static const authRefresh = "/api/v1/auth/refresh";
  static const authLogout = "/api/v1/auth/logout";
  static const authMe = "/api/v1/auth/me";
  static const authRiskDisclaimerStatus = "/api/v1/auth/risk-disclaimer/status";
  static const authRiskDisclaimerAccept = "/api/v1/auth/risk-disclaimer/accept";
  static const tenants = "/api/v1/tenants";
  static const groups = "/api/v1/groups";
  static const brokerAccounts = "/api/v1/broker-accounts";
  static const watchlists = "/api/v1/watchlists";
  static const signals = "/api/v1/signals";
  static const orders = "/api/v1/executions/orders";
  static const positions = "/api/v1/executions/positions";
  static const pnl = "/api/v1/executions/pnl";
  static const notifications = "/api/v1/notifications";
  static const settings = "/api/v1/settings";
  static const modules = "/api/v1/modules";
  static const menus = "/api/v1/menus";
  static const pages = "/api/v1/pages";
  static const forms = "/api/v1/forms";
  static const health = "/api/v1/health";
}
