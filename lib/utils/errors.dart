import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:dio/dio.dart';

String userMessage(Object error) {
  if (error is ApiException) return error.message;
  if (error is DioException) return ApiException.fromDio(error).message;
  if (error is TimeoutException) {
    return 'сервер не отвечает. попробуйте ещё раз.';
  }
  if (error is FormatException) return 'не удалось разобрать ответ сервера.';
  return 'что-то пошло не так. попробуйте ещё раз.';
}
