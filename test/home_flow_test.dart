import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfloor/app.dart';
import 'package:smartfloor/features/auth/domain/entities/auth_user.dart';
import 'package:smartfloor/features/auth/domain/repositories/auth_repository.dart';
import 'package:smartfloor/features/home/data/repositories/mock_project_repository.dart';
import 'package:smartfloor/features/home/domain/entities/project.dart';

class _FakeAuthRepository implements AuthRepository {
  final String signedInName;

  const _FakeAuthRepository({this.signedInName = 'Rebeca'});

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    return AuthUser(
      name: signedInName,
      email: email,
    );
  }

  @override
  Future<AuthUser?> signUp({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String whatsapp,
    String? cep,
    String? city,
    int? age,
  }) async {
    return AuthUser(name: name, email: email);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}
}

void main() {
  const authRepository = _FakeAuthRepository();

  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> openHome(WidgetTester tester) async {
    await tester.tap(find.text('Começar agora'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField).at(0), 'rebeca@email.com');
    await tester.enterText(find.byType(TextFormField).at(1), '123456');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
  }

  testWidgets('login oferece acesso e cadastro', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(const SmartFloorApp());

    await tester.tap(find.text('Começar agora'));
    await tester.pumpAndSettle();

    expect(find.text('Bem-vindo de volta!'), findsOneWidget);
    expect(find.text('Digite seu e-mail'), findsOneWidget);
    expect(find.text('Digite sua senha'), findsOneWidget);
    expect(find.text('Continuar com Google'), findsOneWidget);
    expect(find.text('Cadastre-se'), findsOneWidget);
  });

  testWidgets('cadastre-se abre a tela de cadastro', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(const SmartFloorApp());

    await tester.tap(find.text('Começar agora'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cadastre-se'));
    await tester.pumpAndSettle();

    expect(find.text('Faça o seu cadastro'), findsOneWidget);
    expect(find.text('Nome'), findsOneWidget);
    expect(find.text('Confirmar senha'), findsAtLeastNWidgets(1));
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('a tela inicial apresenta a proposta do SmartFloor', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(const SmartFloorApp());

    expect(find.text('SmartFloor'), findsOneWidget);
    expect(find.text('Transforme espaços em novos planos.'), findsOneWidget);
    expect(find.text('Capturar ambiente'), findsOneWidget);
    expect(find.text('Imagem ou PDF'), findsOneWidget);
    expect(find.text('Plantas'), findsOneWidget);
    expect(find.text('Saiba mais'), findsOneWidget);
    expect(find.text('Planta 2D/3D'), findsNothing);
  });

  testWidgets('rota de callback OAuth desconhecida não encerra o app', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(const SmartFloorApp());

    Navigator.of(tester.element(find.text('SmartFloor'))).pushNamed(
      '/login-callback',
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Transforme espaços em novos planos.'), findsOneWidget);
  });

  testWidgets('Saiba mais explica os recursos do aplicativo', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(const SmartFloorApp());

    await tester.tap(find.text('Saiba mais'));
    await tester.pumpAndSettle();

    expect(find.text('Planeje seu espaço'), findsOneWidget);
    expect(find.text('Entendi'), findsOneWidget);
  });

  testWidgets('Home cumprimenta o usuário e começa sem projetos de exemplo', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(
      const SmartFloorApp(
        authRepository: _FakeAuthRepository(signedInName: 'Ana'),
      ),
    );
    await openHome(tester);

    expect(find.text('Olá, Ana!'), findsOneWidget);
    expect(find.text('Capturar novo ambiente'), findsOneWidget);
    expect(find.text('Você ainda não tem projetos.'), findsOneWidget);
    expect(find.text('Casa da família'), findsNothing);
    expect(find.text('Apartamento'), findsNothing);
    expect(find.text('Escritório'), findsNothing);
  });

  testWidgets('Home mostra projetos retornados pelo repositório', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    final repository = MockProjectRepository(
      initialProjects: [
        Project(
          id: 'sala-1',
          name: 'Sala de estar',
          areaM2: 18,
          createdAt: DateTime(2026, 1, 5),
        ),
      ],
    );
    await tester.pumpWidget(
      SmartFloorApp(
        authRepository: authRepository,
        projectRepository: repository,
      ),
    );
    await openHome(tester);

    expect(find.text('Sala de estar'), findsOneWidget);
    expect(find.text('Você ainda não tem projetos.'), findsNothing);
  });

  testWidgets('login usa o perfil retornado pela autenticação', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(
      const SmartFloorApp(
        authRepository: _FakeAuthRepository(signedInName: 'Ana'),
      ),
    );
    await openHome(tester);

    expect(find.text('Olá, Ana!'), findsOneWidget);
  });

  testWidgets('perfil mostra nome e e-mail retornados pela autenticação', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(
      const SmartFloorApp(
        authRepository: _FakeAuthRepository(signedInName: 'Ana'),
      ),
    );
    await openHome(tester);
    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();

    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('rebeca@email.com'), findsOneWidget);
    expect(find.text('Resumo do perfil'), findsOneWidget);
    expect(find.text('Configurações'), findsOneWidget);
    expect(find.text('Preferências'), findsOneWidget);
    expect(find.text('Ambientes'), findsOneWidget);
    expect(find.text('Ajuda'), findsOneWidget);
    expect(find.text('Sobre o aplicativo'), findsOneWidget);
  });

  testWidgets('tocar no atalho abre a tela de captura com as 3 opções', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(
      const SmartFloorApp(authRepository: authRepository),
    );
    await openHome(tester);

    await tester.tap(find.text('Capturar novo ambiente'));
    await tester.pumpAndSettle();

    expect(find.text('Etapa 1 de 4'), findsOneWidget);
    expect(find.text('Como você quer capturar seu ambiente?'), findsOneWidget);
    expect(find.text('Câmera'), findsOneWidget);
    expect(find.text('Imagem ou PDF'), findsOneWidget);
    expect(find.text('AR / LiDAR'), findsOneWidget);
  });

  testWidgets('a opção AR / LiDAR avisa que ainda não está disponível', (
    WidgetTester tester,
  ) async {
    useTallScreen(tester);
    await tester.pumpWidget(
      const SmartFloorApp(authRepository: authRepository),
    );
    await openHome(tester);

    await tester.tap(find.text('Capturar novo ambiente'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('AR / LiDAR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Escaneamento AR / LiDAR: em breve!'), findsOneWidget);
  });
}
