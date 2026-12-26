import 'dart:convert';

import 'package:grabitt/app_State/cart.dart';
import 'package:grabitt/app_State/locale_provider.dart';
import 'package:grabitt/l10n/app_localizations.dart';
import 'package:grabitt/models/product.dart';
import 'package:grabitt/models/vendor_product.dart';
import 'package:grabitt/pages/cart_page.dart';
import 'package:grabitt/pages/product_details_page.dart';
import 'package:grabitt/utils/api_helper.dart';
import 'package:grabitt/utils/constants.dart';
import 'package:grabitt/utils/shared_classes.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class VendorProductsPage extends StatefulWidget {
  final String vendorId;
  final String vendorName;
  final String catergoryId;
  final String vendorCity;

  const VendorProductsPage({
    super.key,
    required this.vendorId,
    required this.vendorName,
    required this.catergoryId,
    this.vendorCity = '',
  });

  @override
  State<VendorProductsPage> createState() => _VendorProductsPageState();
}

class _VendorProductsPageState extends State<VendorProductsPage> {
  static const int _pageSize = 30;
  final TextEditingController _searchController = TextEditingController();

  List<VendorProduct> _allVendorsProduct = [];
  List<VendorProduct> _filteredVendorsProduct = [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _loadVendorsProducts();
  }

  Future<List<VendorProduct>> fetchVendorProducts(
    String vendorId,
    String catergoryId, [
    String lang = 'en',
    int? page,
    int? pageSize,
  ]) async {
    final pageQuery =
        (page != null && pageSize != null) ? '&page=$page&pageSize=$pageSize' : '';
    final url =
        "https://grabitt.in/webservice.asmx/GetProductsByVendor?vendorid=$vendorId&categoryid=$catergoryId&lang=${Uri.encodeComponent(lang)}$pageQuery";
    // print("+++++++++++++++++++++");
    // print(url);
    // print("__________________________");
    final response =
        await ApiHelper.client
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw const FormatException('Request failed');
    }
    final cleaned = response.body.replaceAll(RegExp(r'<[^>]*>'), '').trim();
    if (cleaned.isEmpty ||
        cleaned.toLowerCase() == "no data" ||
        cleaned.toLowerCase() == "fail") {
      return [];
    }
    final decoded = json.decode(cleaned);
    // print("+++++++++decoded++++++++++++");
    // print(decoded);
    // print("__________________________");
    if (decoded is List) {
      return decoded
          .map<VendorProduct>(
              (e) => VendorProduct.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    throw const FormatException('Unexpected response');
  }

  Future<void> _loadVendorsProducts({bool loadMore = false}) async {
    if (loadMore && (_loadingMore || !_hasMore)) return;
    setState(() {
      _loading = !loadMore;
      _loadingMore = loadMore;
      _loadFailed = false;
    });
    try {
      final lang = LocaleProvider.instance.languageCode;
      final targetPage = loadMore ? _page + 1 : 1;
      final products = await fetchVendorProducts(
        widget.vendorId,
        widget.catergoryId,
        lang,
        targetPage,
        _pageSize,
      );
      final combined =
          loadMore ? [..._allVendorsProduct, ...products] : products;
      _allVendorsProduct = {
        for (final p in combined) p.id: p,
      }.values.toList();
      _page = targetPage;
      _hasMore = products.length >= _pageSize;

      final query = _searchController.text.trim().toLowerCase();
      _filteredVendorsProduct = query.isEmpty
          ? _allVendorsProduct
          : _allVendorsProduct
              .where((v) => v.name.toLowerCase().contains(query))
              .toList();
    } catch (_) {
      _loadFailed = true;
      if (!loadMore) {
        _allVendorsProduct = [];
        _filteredVendorsProduct = [];
      }
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _onSearchChanged(String query) {
    query = query.toLowerCase().trim();
    setState(() {
      if (query.isEmpty) {
        _filteredVendorsProduct = _allVendorsProduct;
      } else {
        _filteredVendorsProduct = _allVendorsProduct
            .where((v) => v.name.toLowerCase().contains(query))
            .toList();
      }
    });
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Container(
        decoration: BoxDecoration(
          color: StoreProfileTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: StoreProfileTheme.border.withValues(alpha: .4)),
          boxShadow: [
            BoxShadow(
              color: StoreProfileTheme.border.withValues(alpha: .15),
              blurRadius: 6,
              offset: const Offset(0, 3),
            )
          ],
        ),
        child: TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context)!.searchProducts,
            prefixIcon: Icon(Icons.search, color: StoreProfileTheme.accentPink),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _searchController.clear();
                      _onSearchChanged("");
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StoreProfileTheme.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: StoreProfileTheme.background,
        centerTitle: true,
        title: Text(
          widget.vendorName,
          style: GoogleFonts.poppins(
            color: StoreProfileTheme.accentPink,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.pinkAccent),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildSearchBar(),
            if (_hasMore)
              TextButton(
                onPressed: _loadingMore
                    ? null
                    : () => _loadVendorsProducts(loadMore: true),
                child: Text(_loadingMore
                    ? 'Loading products…'
                    : 'Load more products'),
              ),
            Expanded(
              child: _loading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: StoreProfileTheme.accentPink,
                      ),
                    )
                  : _loadFailed
                      ? Center(
                          child: TextButton.icon(
                              onPressed: _loadVendorsProducts,
                              icon: const Icon(Icons.refresh),
                              label:
                                  const Text('Could not load products. Retry')))
                      : _filteredVendorsProduct.isEmpty
                          ? _StateMessage(
                              icon: Icons.search_off,
                              message: "No Matching Product",
                            )
                          : ListenableBuilder(
                              listenable: CartService.instance,
                              builder: (context, _) {
                                return RefreshIndicator(
                                  color: StoreProfileTheme.accentPink,
                                  onRefresh: () => _loadVendorsProducts(),
                                  child: GridView.builder(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.all(12),
                                  keyboardDismissBehavior:
                                      ScrollViewKeyboardDismissBehavior.onDrag,
                                  itemCount: _filteredVendorsProduct.length,
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 12,
                                    crossAxisSpacing: 12,
                                    childAspectRatio:
                                        MediaQuery.of(context).size.width < 360
                                            ? 0.63
                                            : 0.69,
                                  ),
                                  itemBuilder: (context, index) {
                                    final p = _filteredVendorsProduct[index];
                                    return _ProductCard(
                                      vendorProduct: p,
                                      vendorId: widget.vendorId,
                                      vendorName: widget.vendorName,
                                      categoryId: widget.catergoryId,
                                      vendorCity: widget.vendorCity,
                                      onTap: () {
                                        final product = Product.fromVendor(p);
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => ProductDetailsPage(
                                                product: product),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                                );
                              },
                            ),
            )
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final VendorProduct vendorProduct;
  final String vendorId;
  final String vendorName;
  final String categoryId;
  final String vendorCity;
  final VoidCallback onTap;

  const _ProductCard({
    required this.vendorProduct,
    required this.vendorId,
    required this.vendorName,
    required this.categoryId,
    required this.vendorCity,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final product = Product.fromVendor(vendorProduct);
    final cart = CartService.instance;
    CartItem? cartItem;
    for (final item in cart.items) {
      if (item.product.id == product.id) {
        cartItem = item;
        break;
      }
    }

    return GestureDetector(
      // Prevent navigation for out of stock products
      onTap: vendorProduct.isActive == 1 ? onTap : null,
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: (vendorProduct.images.isNotEmpty &&
                      vendorProduct.images.first.isNotEmpty)
                  ? CachedNetworkImage(
                      imageUrl: vendorProduct.images.first,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      fadeInDuration: const Duration(milliseconds: 150),
                      memCacheWidth: 400,
                      maxWidthDiskCache: 500,
                      placeholder: (context, url) {
                        return Container(
                          color: Colors.grey[200],
                          child: const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                          ),
                        );
                      },
                      errorWidget: (_, __, ___) => _placeholder(),
                    )
                  : _placeholder(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vendorProduct.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 13),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      "${AppConstants.currencySymbol}${vendorProduct.discountPrice}",
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: StoreProfileTheme.accentPink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: vendorProduct.isActive == 1
                  ? (cartItem == null
                      ? _AddButton(
                          isLoading:
                              cart.isProductUpdating(product.id.toString()),
                          onPressed: () async {
                            final res = await cart.addItem(
                              product,
                              vendorId: vendorId,
                              vendorName: vendorName,
                              vendorCategory: categoryId,
                              vendorCity: vendorCity,
                            );
                            if (!context.mounted) return;

                            final status = res != null
                                ? res['status']?.toString().toLowerCase()
                                : null;

                            final message =
                                (res != null && res['message'] != null)
                                    ? res['message']
                                    : "Something went wrong";

                            // Error Toast
                            if (status == "error") {
                              ToastMessage.error(
                                context: context,
                                msg: message,
                              );
                              return;
                            }

                            // Success Toast
                            ToastMessage.success(
                              context: context,
                              msg: message,
                              actionText: "VIEW CART",
                              onActionTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const CartPage(),
                                  ),
                                );
                              },
                            );
                          },
                        )
                      : _QtyControls(
                          cartItem: cartItem,
                          isLoading:
                              cart.isProductUpdating(product.id.toString()),
                          onIncrease: () => cart.increase(cartItem!),
                          onDecrease: () => cart.decrease(cartItem!),
                        ))
                  : _outOfStock(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: StoreProfileTheme.lightPink.withValues(alpha: .25),
      child: Center(
        child: Icon(
          Icons.image_not_supported,
          size: 48,
          color: StoreProfileTheme.accentPink,
        ),
      ),
    );
  }

  Widget _outOfStock() {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        "Out of Stock",
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.red,
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isLoading;

  const _AddButton({
    required this.onPressed,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StoreProfileTheme.accentPink,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: isLoading ? null : onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add, color: Colors.white, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        AppLocalizations.of(context)!.addToCart,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _QtyControls extends StatelessWidget {
  final CartItem cartItem;
  final VoidCallback onIncrease;
  final VoidCallback onDecrease;
  final bool isLoading;
  const _QtyControls({
    required this.cartItem,
    required this.onIncrease,
    required this.onDecrease,
    required this.isLoading,
  });
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: isLoading ? null : onDecrease,
          icon: Icon(Icons.remove_circle_outline,
              color: StoreProfileTheme.accentPink, size: 24),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  "${cartItem.quantity}",
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: StoreProfileTheme.accentPink,
                  ),
                ),
        ),
        IconButton(
          onPressed: isLoading ? null : onIncrease,
          icon: Icon(Icons.add_circle_outline,
              color: StoreProfileTheme.accentPink, size: 24),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
      ],
    );
  }
}

class _StateMessage extends StatelessWidget {
  final IconData icon;
  final String message;

  const _StateMessage({
    required this.icon,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 70, color: StoreProfileTheme.border),
          const SizedBox(height: 14),
          Text(
            message,
            style: GoogleFonts.poppins(
              fontSize: 15,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}
