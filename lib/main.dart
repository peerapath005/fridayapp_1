import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'NR fashion',
      theme: ThemeData(
        colorSchemeSeed: Colors.deepOrange,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF8F8F8),
      ),
      home: const MyHomePage(),
    );
  }
}

typedef ProductDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

// ไอคอนและสีของสินค้า (ใน Firestore เก็บเฉพาะชื่อ key)
const productStyles = <String, (String, IconData, Color)>{
  'shoes': ('รองเท้า', Icons.directions_run, Color(0xFFBBDEFB)),
  'headphones': ('หูฟัง', Icons.headphones, Color(0xFFFFE0B2)),
  'watch': ('นาฬิกา', Icons.watch, Color(0xFFC8E6C9)),
  'bag': ('กระเป๋า', Icons.shopping_bag, Color(0xFFF8BBD0)),
  'other': ('อื่น ๆ', Icons.inventory_2, Color(0xFFE0E0E0)),
};

String formatPrice(num price) {
  final text = price % 1 == 0
      ? price.toInt().toString()
      : price.toStringAsFixed(2);
  final parts = text.split('.');
  parts[0] = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  return '฿${parts.join('.')}';
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int cartCount = 0;
  int selectedIndex = 0;
  String keyword = '';

  final productsRef = FirebaseFirestore.instance.collection('products');
  late final Stream<QuerySnapshot<Map<String, dynamic>>> productStream =
      productsRef.snapshots();

  void showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
  }

  // ใส่สินค้าเดิม 4 รายการ (ใช้ ID คงที่ กดซ้ำจึงไม่เกิดรายการซ้ำ)
  Future<void> addSampleProducts() async {
    const samples = [
      ('shoes', 'รองเท้าผ้าใบ', 890),
      ('headphones', 'หูฟังไร้สาย', 590),
      ('watch', 'นาฬิกาแฟชั่น', 1290),
      ('bag', 'กระเป๋าสะพาย', 750),
    ];
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final (type, name, price) in samples) {
        batch.set(productsRef.doc(type), {
          'name': name,
          'price': price,
          'type': type,
        });
      }
      await batch.commit();
    } catch (e) {
      showMessage('เพิ่มข้อมูลไม่สำเร็จ: $e');
    }
  }

  // ฟอร์มเดียวใช้ทั้งเพิ่มและแก้ไข
  Future<void> openProductForm([ProductDoc? doc]) async {
    final initialData = doc?.data() ?? const <String, dynamic>{};
    var name = initialData['name']?.toString() ?? '';
    var price = initialData['price']?.toString() ?? '';
    var type = initialData['type']?.toString() ?? 'other';
    if (!productStyles.containsKey(type)) type = 'other';

    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(doc == null ? 'เพิ่มสินค้า' : 'แก้ไขสินค้า'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                onChanged: (value) => name = value,
                decoration: const InputDecoration(labelText: 'ชื่อสินค้า'),
              ),
              TextFormField(
                initialValue: price,
                onChanged: (value) => price = value,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'ราคา (บาท)'),
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'ประเภท'),
                items: [
                  for (final entry in productStyles.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value.$1),
                    ),
                ],
                onChanged: (value) => type = value ?? 'other',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () {
              final number = num.tryParse(price.trim().replaceAll(',', ''));
              if (name.trim().isEmpty ||
                  number == null ||
                  !number.isFinite ||
                  number < 0) {
                showMessage('กรุณากรอกชื่อและราคาให้ถูกต้อง');
                return;
              }
              Navigator.pop(dialogContext, <String, dynamic>{
                'name': name.trim(),
                'price': number,
                'type': type,
              });
            },
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );

    if (data == null) return;
    try {
      if (doc == null) {
        await productsRef.add(data);
      } else {
        await doc.reference.update(data);
      }
      showMessage('บันทึกสินค้าแล้ว');
    } catch (e) {
      showMessage('บันทึกไม่สำเร็จ: $e');
    }
  }

  Future<void> deleteProduct(ProductDoc doc) async {
    final data = doc.data();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ลบสินค้า'),
        content: Text('ต้องการลบ ${data['name'] ?? ''} ใช่ไหม'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await doc.reference.delete();
      showMessage('ลบสินค้าแล้ว');
    } catch (e) {
      showMessage('ลบไม่สำเร็จ: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
        title: const Text(
          'NR FASHION',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        actions: [
          Stack(
            children: [
              IconButton(
                icon: const Icon(Icons.shopping_cart_outlined),
                onPressed: () => showMessage('สินค้าในตะกร้า $cartCount ชิ้น'),
              ),
              if (cartCount > 0)
                Positioned(
                  right: 5,
                  top: 5,
                  child: CircleAvatar(
                    radius: 9,
                    backgroundColor: Colors.yellow,
                    child: Text(
                      '$cartCount',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => openProductForm(),
        tooltip: 'เพิ่มสินค้า',
        child: const Icon(Icons.add),
      ),
      body: SingleChildScrollView(
        child: Padding(
          // เว้นด้านล่างไม่ให้ปุ่ม + บังสินค้า
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Search
              TextField(
                onChanged: (value) {
                  setState(() => keyword = value.trim().toLowerCase());
                },
                decoration: InputDecoration(
                  hintText: 'ค้นหาสินค้าที่คุณต้องการ...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(15),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Promotion Banner
              Container(
                width: double.infinity,
                height: 160,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Colors.deepOrange, Colors.orangeAccent],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'SALE 50%',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'ช้อปวันนี้ ลดราคาพิเศษ!',
                        style: TextStyle(color: Colors.white, fontSize: 18),
                      ),
                      Text(
                        'สินค้าคุณภาพ ราคาสุดคุ้ม',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 25),

              // Categories
              const Text(
                'หมวดหมู่สินค้า',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 15),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  categoryItem(Icons.checkroom, 'เสื้อผ้า'),
                  categoryItem(Icons.devices, 'อุปกรณ์'),
                  categoryItem(Icons.watch, 'นาฬิกา'),
                  categoryItem(Icons.shopping_bag, 'กระเป๋า'),
                ],
              ),

              const SizedBox(height: 25),

              // Products
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'สินค้าแนะนำ',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: const Text('ดูทั้งหมด'),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              productGrid(),
            ],
          ),
        ),
      ),

      // Bottom Navigation
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        selectedItemColor: Colors.deepOrange,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          setState(() => selectedIndex = index);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'หน้าหลัก'),
          BottomNavigationBarItem(
            icon: Icon(Icons.category),
            label: 'หมวดหมู่',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.shopping_cart),
            label: 'ตะกร้า',
          ),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'โปรไฟล์'),
        ],
      ),
    );
  }

  Widget productGrid() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: productStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text('โหลดข้อมูลไม่สำเร็จ: ${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allDocs = snapshot.data!.docs;
        if (allDocs.isEmpty) {
          return Center(
            child: FilledButton(
              onPressed: addSampleProducts,
              child: const Text('เพิ่มสินค้าตัวอย่าง 4 รายการ'),
            ),
          );
        }

        final docs = allDocs.where((doc) {
          final name = (doc.data()['name'] ?? '').toString().toLowerCase();
          return name.contains(keyword);
        }).toList();

        if (docs.isEmpty) {
          return const Center(child: Text('ไม่พบสินค้า'));
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: docs.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 260,
          ),
          itemBuilder: (context, index) => productCard(docs[index]),
        );
      },
    );
  }

  Widget productCard(ProductDoc doc) {
    final data = doc.data();
    final name = (data['name'] ?? '').toString();
    final rawPrice = data['price'];
    final price = rawPrice is num ? rawPrice : 0;
    final style = productStyles[data['type']] ?? productStyles['other']!;

    return Container(
      key: ValueKey(doc.id),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              color: style.$3,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(style.$2, size: 50, color: Colors.deepOrange),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            formatPrice(price),
            style: const TextStyle(
              color: Colors.deepOrange,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 32,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepOrange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () {
                setState(() => cartCount++);
                showMessage('เพิ่ม $name ลงตะกร้าแล้ว');
              },
              child: const Text(
                'เพิ่มลงตะกร้า',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'แก้ไข',
                icon: const Icon(Icons.edit, size: 20),
                onPressed: () => openProductForm(doc),
              ),
              IconButton(
                tooltip: 'ลบ',
                icon: const Icon(Icons.delete, size: 20),
                onPressed: () => deleteProduct(doc),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget categoryItem(IconData icon, String name) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(icon, size: 30, color: Colors.deepOrange),
        ),
        const SizedBox(height: 8),
        Text(name, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}