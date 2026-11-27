import 'package:flutter/material.dart';

class CategoryGroup {
  final String name;
  final String emoji;
  final List<CategoryItem> items;
  const CategoryGroup({required this.name, required this.emoji, required this.items});
}

class CategoryItem {
  final String name;
  final String emoji;
  const CategoryItem({required this.name, required this.emoji});
}

const kCategoryGroups = <CategoryGroup>[
  CategoryGroup(name: 'Food & Drinks', emoji: '🍔', items: [
    CategoryItem(name: 'Coffee', emoji: '☕'),
    CategoryItem(name: 'Delivery', emoji: '🛵'),
    CategoryItem(name: 'Food', emoji: '🍔'),
    CategoryItem(name: 'Groceries', emoji: '🥦'),
    CategoryItem(name: 'Restaurants', emoji: '🍽️'),
  ]),
  CategoryGroup(name: 'Transport', emoji: '🚗', items: [
    CategoryItem(name: 'Car Care', emoji: '🔧'),
    CategoryItem(name: 'Fuel', emoji: '⛽'),
    CategoryItem(name: 'Transportation', emoji: '🚗'),
  ]),
  CategoryGroup(name: 'Bills', emoji: '🧾', items: [
    CategoryItem(name: 'Installments', emoji: '🧾'),
    CategoryItem(name: 'Mobile & Internet', emoji: '📶'),
    CategoryItem(name: 'Subscriptions', emoji: '🔁'),
    CategoryItem(name: 'Utilities', emoji: '💡'),
  ]),
  CategoryGroup(name: 'Shopping', emoji: '🛍️', items: [
    CategoryItem(name: 'Clothes', emoji: '👕'),
    CategoryItem(name: 'Shopping', emoji: '🛒'),
  ]),
  CategoryGroup(name: 'Home', emoji: '🏠', items: [
    CategoryItem(name: 'Home', emoji: '🏡'),
    CategoryItem(name: 'Rent', emoji: '🔑'),
  ]),
  CategoryGroup(name: 'Health & Care', emoji: '❤️', items: [
    CategoryItem(name: 'Gym & Sports', emoji: '🏋️'),
    CategoryItem(name: 'Health', emoji: '🏥'),
    CategoryItem(name: 'Personal Care', emoji: '💆'),
    CategoryItem(name: 'Pharmacy', emoji: '💊'),
  ]),
  CategoryGroup(name: 'Fun & Travel', emoji: '🎉', items: [
    CategoryItem(name: 'Entertainment', emoji: '🎬'),
    CategoryItem(name: 'Travel', emoji: '✈️'),
  ]),
  CategoryGroup(name: 'Giving & Family', emoji: '🙌', items: [
    CategoryItem(name: 'Charity', emoji: '🤲'),
    CategoryItem(name: 'Family', emoji: '👨‍👩‍👧‍👦'),
    CategoryItem(name: 'Gifts', emoji: '🎀'),
  ]),
  CategoryGroup(name: 'Work & Study', emoji: '🎓', items: [
    CategoryItem(name: 'Education', emoji: '🎓'),
    CategoryItem(name: 'Work', emoji: '💼'),
  ]),
];

class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key, this.picker = false});
  final bool picker;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F6F4),
      appBar: AppBar(
        title: const Text('Categories'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F1B33),
        elevation: 0,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: kCategoryGroups.length,
        itemBuilder: (context, index) {
          final group = kCategoryGroups[index];
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFDCE6E2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      Text(group.emoji, style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Text(group.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F1B33))),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ...group.items.map((item) => ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFE1F0EA),
                        child: Text(item.emoji, style: const TextStyle(fontSize: 20)),
                      ),
                      title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w500, color: Color(0xFF0F1B33))),
                      trailing: picker ? const Icon(Icons.chevron_right, color: Color(0xFF566176)) : null,
                      onTap: picker ? () => Navigator.pop(context, item.name) : null,
                    )),
              ],
            ),
          );
        },
      ),
    );
  }
}
