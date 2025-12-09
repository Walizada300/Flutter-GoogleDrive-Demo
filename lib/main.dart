import 'package:drive_demo/home_page.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drive Demo',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: HomePageScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
