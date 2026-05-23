import 'package:flutter/material.dart';
import '../models/category_model.dart';
import '../services/category_service.dart';
import '../services/auth_service.dart';
import '../widgets/favorites_section.dart';
import 'chat_rooms_page.dart';
import 'missions_page.dart';
import 'profile_page.dart';
import 'chatbot_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final CategoryService _categoryService = CategoryService();
  final AuthService _authService = AuthService();
  final TextEditingController searchController = TextEditingController();

  bool isLoading = true;

  List<CategoryModel> categories = [];
  List<CategoryModel> filteredCategories = [];

  String userName = 'Usuario';

  List<Map<String, dynamic>> chatbotMessages = [];

  int _currentIndex = 0;

  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    loadInitialData();
  }

  @override
  void dispose() {
    searchController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  String get userInitials {
    final parts = userName
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();

    if (parts.isEmpty) return 'U';

    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }

    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  Future<void> loadInitialData() async {
    await Future.wait([
      loadUserData(),
      loadCategories(),
    ]);
  }

  Future<void> loadUserData() async {
    try {
      final savedName = await _authService.getUserName();

      if (!mounted) return;

      setState(() {
        userName = savedName?.trim().isNotEmpty == true
            ? savedName!.trim()
            : 'Usuario';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        userName = 'Usuario';
      });
    }
  }

  Future<void> loadCategories() async {
    try {
      final result = await _categoryService.getCategories();

      if (!mounted) return;

      setState(() {
        categories = result;
        filteredCategories = result;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        categories = [];
        filteredCategories = [];
      });
    } finally {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });
    }
  }

  void filterCategories(String query) {
    final q = query.toLowerCase().trim();

    setState(() {
      if (q.isEmpty) {
        filteredCategories = categories;
      } else {
        filteredCategories = categories.where((category) {
          return category.name.toLowerCase().contains(q);
        }).toList();
      }
    });
  }

  IconData getCategoryIcon(String name) {
    switch (name.toLowerCase()) {
      case 'electricidad':
        return Icons.bolt_rounded;

      case 'plomería':
      case 'plomeria':
        return Icons.plumbing_rounded;

      case 'mudanzas':
        return Icons.local_shipping_rounded;

      case 'arreglos':
        return Icons.build_rounded;

      default:
        return Icons.home_repair_service_rounded;
    }
  }

  Color getCategoryColor(String name) {
    switch (name.toLowerCase()) {
      case 'electricidad':
        return const Color(0xFF2563EB);

      case 'plomería':
      case 'plomeria':
        return const Color(0xFFF97316);

      case 'mudanzas':
        return const Color(0xFF06B6D4);

      case 'arreglos':
        return const Color(0xFF8B5CF6);

      default:
        return const Color(0xFF64748B);
    }
  }

  Color getCategoryBgColor(String name) {
    switch (name.toLowerCase()) {
      case 'electricidad':
        return const Color(0xFFEFF6FF);

      case 'plomería':
      case 'plomeria':
        return const Color(0xFFFFF7ED);

      case 'mudanzas':
        return const Color(0xFFECFEFF);

      case 'arreglos':
        return const Color(0xFFF5F3FF);

      default:
        return const Color(0xFFF1F5F9);
    }
  }

  String getCategoryImage(String name) {
  switch (name.toLowerCase()) {
    case 'electricidad':
      return 'https://images.unsplash.com/photo-1621905252507-b35492cc74b4?w=1000';

    case 'plomería':
    case 'plomeria':
      return 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?w=1000';

    case 'mudanzas':
      return 'https://images.unsplash.com/photo-1600518464441-9154a4dea21b?w=1000';

    case 'arreglos':
      return 'https://images.unsplash.com/photo-1504307651254-35680f356dfd?w=1000';

    default:
      return 'https://images.unsplash.com/photo-1521791136064-7986c2920216?w=1000';
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFFF5F7FB),

      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,

      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 82),
        child: FloatingActionButton(
          elevation: 8,
          backgroundColor: const Color(0xFF2563EB),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Icon(
            Icons.support_agent_rounded,
            color: Colors.white,
          ),
          onPressed: () {
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) {
                return ChatbotPage(
                  messages: chatbotMessages,
                  onMessagesChanged: (newMessages) {
                    setState(() {
                      chatbotMessages = newMessages;
                    });
                  },
                );
              },
            );
          },
        ),
      ),

      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(),
              )
            : Column(
                children: [
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildHomeContent(),
                        const MissionsPage(),
                        const ChatRoomsPage(role: 'client'),
                        const ProfilePage(),
                      ],
                    ),
                  ),
                  _buildBottomNav(),
                ],
              ),
      ),
    );
  }

  Widget _buildHomeContent() {
    return RefreshIndicator(
      onRefresh: loadInitialData,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 95),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),

              const SizedBox(height: 24),

              _buildSearchBar(),

              const SizedBox(height: 22),

              _buildQuickActions(),

              const SizedBox(height: 28),

              _buildExpressCard(),

              const SizedBox(height: 24),

              _buildPublishMissionButton(),

              const SizedBox(height: 28),

              const FavoritesSection(),

              const SizedBox(height: 30),

              _buildCategoryHeader(),

              const SizedBox(height: 18),

              _buildCategoriesGrid(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xFF2563EB),
                Color(0xFF3B82F6),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Center(
            child: Text(
              userInitials,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hola, $userName',
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),

              const SizedBox(height: 2),

              const Text(
                '¿Qué necesitas hoy?',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),

        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              const Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 28,
                ),
              ),

              Positioned(
                top: 14,
                right: 14,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 62,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: TextField(
        controller: searchController,
        onChanged: filterCategories,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
        decoration: const InputDecoration(
          border: InputBorder.none,
          hintText: 'Busca servicios o trabajadores',
          hintStyle: TextStyle(
            color: Color(0xFF94A3B8),
            fontSize: 15,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 28,
            color: Color(0xFF64748B),
          ),
          contentPadding: EdgeInsets.symmetric(vertical: 18),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    final items = [
      {
        'icon': Icons.flash_on_rounded,
        'title': 'Urgente',
        'color': const Color(0xFFF97316),
      },
      {
        'icon': Icons.history_rounded,
        'title': 'Recientes',
        'color': const Color(0xFF8B5CF6),
      },
      {
        'icon': Icons.favorite_rounded,
        'title': 'Favoritos',
        'color': const Color(0xFFEF4444),
      },
      {
        'icon': Icons.star_rounded,
        'title': 'Top rated',
        'color': const Color(0xFF06B6D4),
      },
    ];

    return SizedBox(
      height: 58,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final item = items[index];

          return Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x10000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: (item['color'] as Color).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    item['icon'] as IconData,
                    color: item['color'] as Color,
                    size: 20,
                  ),
                ),

                const SizedBox(width: 10),

                Text(
                  item['title'] as String,
                  style: TextStyle(
                    color: item['color'] as Color,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

Widget _buildExpressCard() {
  return Container(
    height: 220,
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(30),
      boxShadow: const [
        BoxShadow(
          color: Color(0x1A2563EB),
          blurRadius: 20,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.network(
              'https://images.unsplash.com/photo-1505693416388-ac5ce068fe85?w=1200',
              fit: BoxFit.cover,
            ),
          ),

          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    const Color(0xFF2563EB).withOpacity(0.92),
                    const Color(0xFF2563EB).withOpacity(0.72),
                    const Color(0xFF2563EB).withOpacity(0.40),
                  ],
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.flash_on_rounded,
                        color: Colors.white,
                        size: 18,
                      ),

                      SizedBox(width: 6),

                      Text(
                        'Misión Prioritaria',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),

                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Misiones\nExpress',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1,
                        fontWeight: FontWeight.w900,
                      ),
                    ),

                    SizedBox(height: 14),

                    SizedBox(
                      width: 300,
                      child: Text(
                        'Encuentra ayuda inmediata para cualquier emergencia en minutos.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
  Widget _buildPublishMissionButton() {
    return SizedBox(
      width: double.infinity,
      height: 72,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF2563EB),
          elevation: 10,
          shadowColor: const Color(0x332563EB),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        onPressed: () {},
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Color(0x33FFFFFF),
              child: Icon(
                Icons.add_rounded,
                color: Colors.white,
              ),
            ),

            SizedBox(width: 12),

            Text(
              'Publicar misión',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryHeader() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Categorías',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
        ),

        TextButton(
          onPressed: () {},
          child: const Text(
            'Ver todas',
            style: TextStyle(
              color: Color(0xFF2563EB),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

 Widget _buildCategoriesGrid() {
  if (filteredCategories.isEmpty) {
    return const Padding(
      padding: EdgeInsets.only(top: 40),
      child: Center(
        child: Text(
          'No se encontraron categorías',
          style: TextStyle(
            fontSize: 16,
            color: Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  return GridView.builder(
    itemCount: filteredCategories.length,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      crossAxisSpacing: 18,
      mainAxisSpacing: 18,
      childAspectRatio: 0.95,
    ),
    itemBuilder: (context, index) {
      final category = filteredCategories[index];

      return GestureDetector(
        onTap: () {
          Navigator.pushNamed(
            context,
            '/category-services',
            arguments: category,
          );
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12000000),
                blurRadius: 16,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.network(
                    getCategoryImage(category.name),
                    fit: BoxFit.cover,
                  ),
                ),

                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withOpacity(0.08),
                          Colors.black.withOpacity(0.55),
                        ],
                      ),
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.25),
                          ),
                        ),
                        child: Icon(
                          getCategoryIcon(category.name),
                          color: Colors.white,
                          size: 28,
                        ),
                      ),

                      const Spacer(),

                      Text(
                        category.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 6),

                      const Text(
                        'Explorar servicios',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

  Widget _buildBottomNav() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _BottomItem(
            icon: Icons.home_rounded,
            label: 'Inicio',
            selected: _currentIndex == 0,
            onTap: () {
              setState(() => _currentIndex = 0);
              _pageController.jumpToPage(0);
            },
          ),

          _BottomItem(
            icon: Icons.assignment_rounded,
            label: 'Misiones',
            selected: _currentIndex == 1,
            onTap: () {
              setState(() => _currentIndex = 1);
              _pageController.jumpToPage(1);
            },
          ),

          _BottomItem(
            icon: Icons.chat_bubble_rounded,
            label: 'Mensajes',
            selected: _currentIndex == 2,
            onTap: () {
              setState(() => _currentIndex = 2);
              _pageController.jumpToPage(2);
            },
          ),

          _BottomItem(
            icon: Icons.person_rounded,
            label: 'Perfil',
            selected: _currentIndex == 3,
            onTap: () {
              setState(() => _currentIndex = 3);
              _pageController.jumpToPage(3);
            },
          ),
        ],
      ),
    );
  }
}

class _BottomItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _BottomItem({
    required this.icon,
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? const Color(0xFF2563EB)
        : const Color(0xFF94A3B8);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFEFF6FF)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: color,
              size: 28,
            ),

            const SizedBox(height: 4),

            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight:
                    selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}