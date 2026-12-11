import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:grabitt/app_State/cart.dart';
import 'package:grabitt/models/address_model.dart';
import 'package:grabitt/models/vender.dart';
import 'package:grabitt/utils/constants.dart';
import 'package:grabitt/utils/shared_classes.dart';

/// Returns `true` if the cart is empty or the target location matches the
/// cart's current vendor location (same pincode, same city, or vendor present
/// in [targetVendors]).
bool isSameCartLocation({
  String? targetPincode,
  String? targetCity,
  AddressModel? targetAddress,
  List<Vendor>? targetVendors,
}) {
  if (CartService.instance.count == 0) return true;

  final cartPin = CartService.instance.vendorPincode.trim();
  final cartC = CartService.instance.vendorCity.trim().toUpperCase();
  final cartVendorId = CartService.instance.vendorId.trim();

  final targetPin = (targetPincode ?? targetAddress?.pincode ?? '').trim();
  final targetC =
      (targetCity ?? targetAddress?.city ?? '').trim().toUpperCase();

  if (targetPin.isNotEmpty && cartPin.isNotEmpty && targetPin == cartPin) {
    return true;
  }
  if (targetC.isNotEmpty && cartC.isNotEmpty && targetC == cartC) {
    return true;
  }
  if (cartVendorId.isNotEmpty &&
      targetVendors != null &&
      targetVendors.any((v) => v.id.trim() == cartVendorId)) {
    return true;
  }
  return false;
}

/// Checks whether changing to the target location conflicts with items in the
/// cart. If it does, prompts the user and clears the cart on confirmation.
///
/// Returns `true` if it is safe to proceed with the location change (cart was
/// empty, same delivery zone, or user confirmed and server clear succeeded).
Future<bool> confirmLocationChangeAndClearCart({
  required BuildContext context,
  String? targetPincode,
  String? targetCity,
  AddressModel? targetAddress,
  List<Vendor>? targetVendors,
  String title = 'Change Delivery Location?',
  String confirmLabel = 'Clear Cart & Proceed',
  String? customMessage,
}) async {
  if (isSameCartLocation(
    targetPincode: targetPincode,
    targetCity: targetCity,
    targetAddress: targetAddress,
    targetVendors: targetVendors,
  )) {
    return true;
  }

  final cartCount = CartService.instance.count;
  final vendorName = CartService.instance.vendorName;
  final displayName =
      vendorName.isNotEmpty ? vendorName : 'a restaurant/store';
  final cartPin = CartService.instance.vendorPincode.trim();
  final cartC = CartService.instance.vendorCity.trim().toUpperCase();
  final targetPin = (targetPincode ?? targetAddress?.pincode ?? '').trim();
  final targetC =
      (targetCity ?? targetAddress?.city ?? '').trim().toUpperCase();

  final currentLocName = cartC.isNotEmpty
      ? cartC
      : (cartPin.isNotEmpty ? 'Pincode $cartPin' : 'your current location');
  final targetLocName = targetPin.isNotEmpty
      ? 'Pincode $targetPin'
      : (targetC.isNotEmpty ? targetC : 'a new location');

  final message = customMessage ??
      'Your cart contains $cartCount item${cartCount > 1 ? "s" : ""} from $displayName ($currentLocName).\n\nChanging delivery location to $targetLocName will clear your current cart.';

  final bool? confirm = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: 16,
          color: Colors.black87,
        ),
      ),
      content: Text(
        message,
        style: GoogleFonts.poppins(
          fontSize: 13,
          color: Colors.grey[700],
          height: 1.4,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(
            'Cancel',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w500,
              color: Colors.grey[600],
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: StoreProfileTheme.accentPink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            elevation: 0,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(
            confirmLabel,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    ),
  );

  if (confirm != true) return false;

  final success = await CartService.instance.clearCart(syncServer: true);
  if (!success) {
    if (context.mounted) {
      ToastMessage.error(
        context: context,
        msg:
            'Failed to clear cart on server. Please check your internet connection and try again.',
      );
    }
    return false;
  }
  return true;
}
