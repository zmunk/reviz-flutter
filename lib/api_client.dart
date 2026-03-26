import 'package:dio/dio.dart';

const apiBaseUrl = 'http://127.0.0.1:8000';
final dio =
    Dio(BaseOptions(baseUrl: apiBaseUrl, extra: {'withCredentials': true}));
