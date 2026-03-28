import 'package:dio/dio.dart';

const apiBaseUrl = 'https://reviz.zmunk.dev/api';
final dio =
    Dio(BaseOptions(baseUrl: apiBaseUrl, extra: {'withCredentials': true}));
