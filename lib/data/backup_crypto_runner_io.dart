import 'dart:isolate';

Future<T> runCryptoTask<T>(Future<T> Function() task) => Isolate.run(task);
