import 'package:dio/dio.dart';
import './api_client.dart';
import './endpoints.dart';

class TradingService {
  // Broker accounts
  Future<dynamic> getBrokerAccounts({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.brokerAccounts, queryParameters: query);
  Future<dynamic> createBrokerAccount(dynamic data) =>
      ApiClient.instance.post(Endpoints.brokerAccounts, data: data);
  Future<dynamic> updateBrokerAccount(String id, dynamic data) =>
      ApiClient.instance.patch(Endpoints.brokerAccounts + '/$id', data: data);
  Future<dynamic> deleteBrokerAccount(String id) =>
      ApiClient.instance.delete(Endpoints.brokerAccounts + '/$id');
  Future<dynamic> connectBrokerAccount(String id) =>
      ApiClient.instance.post(Endpoints.brokerAccounts + '/$id/connect');

  // Groups
  Future<dynamic> getGroups({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.groups, queryParameters: query);
  Future<dynamic> createGroup(dynamic data) =>
      ApiClient.instance.post(Endpoints.groups, data: data);
  Future<dynamic> updateGroup(String id, dynamic data) =>
      ApiClient.instance.patch(Endpoints.groups + '/$id', data: data);
  Future<dynamic> deleteGroup(String id) =>
      ApiClient.instance.delete(Endpoints.groups + '/$id');
  Future<dynamic> addGroupChild(String id, dynamic data) =>
      ApiClient.instance.post(Endpoints.groups + '/$id/children', data: data);

  // Watchlists
  Future<dynamic> getWatchlists({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.watchlists, queryParameters: query);
  Future<dynamic> createWatchlist(dynamic data) =>
      ApiClient.instance.post(Endpoints.watchlists, data: data);
  Future<dynamic> addWatchlistSymbol(String id, dynamic data) =>
      ApiClient.instance.post(Endpoints.watchlists + '/$id/symbols', data: data);

  // Signals
  Future<dynamic> createSignal(dynamic data) =>
      ApiClient.instance.post(Endpoints.signals, data: data);
  Future<dynamic> getSignals({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.signals, queryParameters: query);

  // Orders
  Future<dynamic> getOrders({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.orders, queryParameters: query);

  // Positions
  Future<dynamic> getPositions({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.positions, queryParameters: query);

  // Holdings
  Future<dynamic> getHoldings({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.holdings, queryParameters: query);

  // P&L
  Future<dynamic> getPnL({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.pnl, queryParameters: query);

  // Notifications
  Future<dynamic> getAdminNotifications({Map<String, dynamic>? query}) =>
      ApiClient.instance.get('/api/v1/admin/notifications', queryParameters: query);

  // Favorites
  Future<dynamic> getUserFavorites({Map<String, dynamic>? query}) =>
      ApiClient.instance.get('/api/v1/users/favorites', queryParameters: query);
}