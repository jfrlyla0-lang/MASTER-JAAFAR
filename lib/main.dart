
import 'package:flutter/material.dart';
import 'data/local_database.dart';
import 'domain/forecast/poisson_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LocalDatabase.instance.database;
  runApp(const MasterJaafarApp());
}

class MasterJaafarApp extends StatelessWidget {
  const MasterJaafarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MASTER.JAAFAR',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF174A36),
        ),
        useMaterial3: true,
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final demo = const PoissonModel(maxGoals: 8).predict(
      homeExpectedGoals: 1.35,
      awayExpectedGoals: 1.05,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('MASTER.JAAFAR'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'محرك التحليل',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'هذه نسخة تأسيسية. لن تظهر توقعات مباريات حقيقية قبل '
            'ربط مصدر بيانات موثوق والتحقق من اكتمال الإحصاءات.',
          ),
          const SizedBox(height: 20),
          const Card(
            child: ListTile(
              title: Text('قاعدة البيانات المحلية'),
              subtitle: Text(
                'SQLite — جاهزة لحفظ الفرق والمباريات والتوقعات.',
              ),
              leading: Icon(Icons.storage),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اختبار داخلي للنموذج',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'قيم افتراضية للتأكد من عمل الحسابات فقط، '
                    'وليست توقعاً لمباراة.',
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'فوز صاحب الأرض: '
                    '${(demo.homeWin * 100).toStringAsFixed(1)}%',
                  ),
                  Text(
                    'تعادل: '
                    '${(demo.draw * 100).toStringAsFixed(1)}%',
                  ),
                  Text(
                    'فوز الضيف: '
                    '${(demo.awayWin * 100).toStringAsFixed(1)}%',
                  ),
                  Text(
                    'كلاهما يسجل: '
                    '${(demo.bothTeamsToScore * 100).toStringAsFixed(1)}%',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
