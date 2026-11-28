import 'dart:convert';

import 'package:http/http.dart' as http;

class CepLookupService {
  const CepLookupService();

  Future<String> lookupCity(String cep) async {
    final digits = cep.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) {
      throw const FormatException('Informe um CEP com 8 dígitos.');
    }

    final response = await http
        .get(Uri.https('viacep.com.br', '/ws/$digits/json/'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw http.ClientException('Não foi possível consultar o CEP.');
    }

    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic> || data['erro'] == true) {
      throw const FormatException('CEP não encontrado.');
    }
    final city = data['localidade'];
    if (city is! String || city.isEmpty) {
      throw const FormatException('A consulta não retornou uma cidade.');
    }
    return city;
  }
}
