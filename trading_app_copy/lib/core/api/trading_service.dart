import 'package:dio/dio.dart';
import './api_client.dart';
import './endpoints.dart';

class TradingService {
  // Broker accounts
  Future<dynamic> getBrokers() => ApiClient.instance.get(Endpoints.brokerAccounts + '/brokers');
  Future<dynamic> connectBrokerAccountWithTotp(String id, String totp) =>
      ApiClient.instance.post(Endpoints.brokerAccounts + '/$id/connect', data: {'totp': totp});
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
  Future<dynamic> removeGroupChild(String groupAccountId) =>
      ApiClient.instance.delete(Endpoints.groups + '/children/$groupAccountId');

  // Watchlists
  Future<dynamic> getWatchlists({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.watchlists, queryParameters: query);
  Future<dynamic> createWatchlist(dynamic data) =>
      ApiClient.instance.post(Endpoints.watchlists, data: data);
  Future<dynamic> updateWatchlist(String id, dynamic data) =>
      ApiClient.instance.patch(Endpoints.watchlists + '/$id', data: data);
  Future<dynamic> addWatchlistSymbol(String id, dynamic data) =>
      ApiClient.instance.post(Endpoints.watchlists + '/$id/symbols', data: data);
  Future<dynamic> removeWatchlistSymbol(String id) =>
      ApiClient.instance.delete(Endpoints.watchlists + '/symbols/$id');
  Future<dynamic> updateWatchlistSymbol(String watchlistId, String symbolId, dynamic data) =>
      ApiClient.instance.patch(Endpoints.watchlists + '/$watchlistId/symbols/$symbolId', data: data);
  Future<dynamic> deleteWatchlist(String id) => ApiClient.instance.delete(Endpoints.watchlists + '/$id');
  Future<dynamic> searchInstruments(String query, {String? exchange}) =>
      ApiClient.instance.get('/api/v1/market-data/instruments/search', queryParameters: {'q': query, if (exchange != null) 'exchange': exchange});

  // Signals
  Future<dynamic> createSignal(dynamic data) =>
      ApiClient.instance.post(Endpoints.signals, data: data);
  Future<dynamic> getSignals({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.signals, queryParameters: query);

  // Orders
  Future<dynamic> getOrders({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.orders, queryParameters: query);
  Future<dynamic> modifyBrokerOrder(String id, dynamic data) =>
      ApiClient.instance.patch('/api/v1/executions/orders/$id', data: data);
  Future<dynamic> cancelBrokerOrder(String id) =>
      ApiClient.instance.post('/api/v1/executions/orders/$id/cancel');

  Future<dynamic> placePaperOrder(dynamic data) =>
      ApiClient.instance.post(Endpoints.orders, data: data);
  Future<dynamic> placeLiveGroupOrder(dynamic data) =>
      ApiClient.instance.post('/api/v1/executions/live-orders', data: data);
  Future<dynamic> getPositions({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.positions, queryParameters: query);
  Future<dynamic> getPnl({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.pnl, queryParameters: query);

  // Notifications
  Future<dynamic> getAdminNotifications({Map<String, dynamic>? query}) =>
      ApiClient.instance.get(Endpoints.notifications, queryParameters: query);

  // Favorites
  Future<dynamic> getUserFavorites({Map<String, dynamic>? query}) =>
      ApiClient.instance.get('/api/v1/favorites', queryParameters: query);
}
