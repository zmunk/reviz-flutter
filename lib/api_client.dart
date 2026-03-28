import 'package:dio/dio.dart';

const apiBaseUrl = 'https://y2upx4c5hh.execute-api.us-east-1.amazonaws.com';
final dio =
    Dio(BaseOptions(baseUrl: apiBaseUrl, extra: {'withCredentials': true}));
