import 'package:grabitt/app_State/cart.dart';
import 'package:grabitt/services/selected_address_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:grabitt/l10n/app_localizations.dart';
import 'package:grabitt/utils/app_logger.dart';
import 'package:grabitt/utils/cart_location_helper.dart';
import 'package:grabitt/models/address_model.dart';
import 'package:grabitt/services/address_api_service.dart';
import 'package:grabitt/services/auth_service.dart';
import 'package:grabitt/utils/constants.dart';
import 'package:grabitt/utils/shared_classes.dart';

class AddressManagementPage extends StatefulWidget {
  const AddressManagementPage({super.key});

  @override
  State<AddressManagementPage> createState() => _AddressManagementPageState();
}

class _AddressManagementPageState extends State<AddressManagementPage> {
  static const _tag = 'AddressManagementPage';

  List<AddressModel> _addresses = [];
  bool _loading = true;
  String? _userId;
  String? _selectedAddressId;

  @override
  void initState() {
    super.initState();
    _loadUserAndAddresses();
  }

  Future<void> _loadUserAndAddresses() async {
    AppLogger.d(_tag, 'Loading user and addresses');
    setState(() => _loading = true);
    final user = await AuthService.instance.getSavedUser();
    final uid = user?['ID']?.toString() ?? user?['UserID']?.toString() ?? '';

    if (uid.isEmpty) {
      AppLogger.w(_tag, 'No saved user found while loading addresses');
      setState(() {
        _userId = null;
        _addresses = [];
        _selectedAddressId = null;
        _loading = false;
      });
      return;
    }
    _userId = uid;
    final list = await getAddressByUser(uid);
    final saved = await SelectedAddressStorage.instance.load();
    String? selectedId;
    if (saved != null && list.any((a) => a.id == saved.id)) {
      final match = list.firstWhere((a) => a.id == saved.id);
      selectedId = match.id.toString();
      if (match.pincode != saved.pincode ||
          match.city != saved.city ||
          match.addressLine1 != saved.addressLine1 ||
          match.lan != saved.lan ||
          match.lon != saved.lon) {
        if (!isSameCartLocation(targetAddress: match) && mounted) {
          await confirmLocationChangeAndClearCart(
            context: context,
            targetAddress: match,
            targetPincode: match.pincode,
            targetCity: match.city,
          );
        }
        await SelectedAddressStorage.instance.save(match);
      }
    } else if (list.isNotEmpty) {
      final first = list.first;
      if (!isSameCartLocation(targetAddress: first) && mounted) {
        await confirmLocationChangeAndClearCart(
          context: context,
          targetAddress: first,
          targetPincode: first.pincode,
          targetCity: first.city,
        );
      }
      await SelectedAddressStorage.instance.save(first);
      selectedId = first.id.toString();
    } else {
      await SelectedAddressStorage.instance.clear();
    }
    if (mounted) {
      setState(() {
        _addresses = list;
        _selectedAddressId = selectedId;
        _loading = false;
      });
    }
  }

  Future<void> _openAddAddress() async {
    if (_userId == null || _userId!.isEmpty) {
      ToastMessage.warning(
        context: context,
        msg: 'Please log in to add address',
      );
      return;
    }
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddressFormPage(userId: _userId!),
      ),
    );
    if (result == true && mounted) {
      await _loadUserAndAddresses();
    }
  }

  Future<void> _openEditAddress(AddressModel address) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddressFormPage(
          userId: _userId ?? address.userID,
          address: address,
        ),
      ),
    );
    if (result == true && mounted) {
      await _loadUserAndAddresses();
    }
  }

  Future<void> _deleteAddress(AddressModel address) async {
    final selected = await SelectedAddressStorage.instance.load();
    if (!mounted) return;

    final isDeletingSelected = selected != null && selected.id == address.id;
    final remaining =
        _addresses.where((a) => a.id != address.id).toList(growable: false);
    final AddressModel? fallbackAddress =
        remaining.isNotEmpty ? remaining.first : null;

    final needsCartClear = isDeletingSelected &&
        CartService.instance.count > 0 &&
        (fallbackAddress == null ||
            !isSameCartLocation(targetAddress: fallbackAddress));

    if (needsCartClear) {
      final cartCount = CartService.instance.count;
      final vendorName = CartService.instance.vendorName;
      final displayName =
          vendorName.isNotEmpty ? vendorName : 'a restaurant/store';
      final fallbackName = fallbackAddress == null
          ? 'no active address'
          : (fallbackAddress.city.isNotEmpty
              ? fallbackAddress.city
              : 'Pincode ${fallbackAddress.pincode}');

      final proceed = await confirmLocationChangeAndClearCart(
        context: context,
        targetAddress: fallbackAddress,
        targetPincode: fallbackAddress?.pincode ?? '',
        targetCity: fallbackAddress?.city ?? '',
        title: 'Delete Address & Clear Cart?',
        confirmLabel: 'Delete & Clear Cart',
        customMessage:
            'Your cart contains $cartCount item${cartCount > 1 ? "s" : ""} from $displayName.\n\nDeleting your active address${fallbackAddress != null ? " will switch delivery to $fallbackName and" : " will"} clear your current cart.',
      );
      if (!proceed || !mounted) return;
    } else {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete Address'),
          content: Text('Delete this address?\n${address.displaySummary}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    AppLogger.d(_tag, 'Deleting address id=${address.id}');
    final success = await deleteAddress(address.id);
    if (!mounted) return;
    if (success) {
      if (isDeletingSelected) {
        await Future.delayed(const Duration(milliseconds: 300));
        final updatedAddresses = await getAddressByUser(_userId!);
        if (updatedAddresses.isNotEmpty) {
          await SelectedAddressStorage.instance.save(updatedAddresses.first);
          setState(
              () => _selectedAddressId = updatedAddresses.first.id.toString());
        } else {
          await SelectedAddressStorage.instance.clear();
          setState(() => _selectedAddressId = null);
        }
      }
      if (!mounted) return;
      ToastMessage.success(context: context, msg: 'Address deleted');
      await _loadUserAndAddresses();
    } else {
      ToastMessage.error(context: context, msg: 'Failed to delete address');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StoreProfileTheme.background,
      appBar: AppBar(
        backgroundColor: StoreProfileTheme.background,
        elevation: 0,
        title: Text(
          AppLocalizations.of(context)!.manageAddress,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: StoreProfileTheme.accentPink,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  color: StoreProfileTheme.accentPink),
            )
          : _userId == null || _userId!.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.person_off,
                            size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text(
                          AppLocalizations.of(context)!
                              .pleaseLogInToManageAddresses,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _addresses.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.location_off_outlined,
                            size: 72,
                            color: StoreProfileTheme.accentPink
                                .withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No addresses yet',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: StoreProfileTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tap + to add an address',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: StoreProfileTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadUserAndAddresses,
                      color: StoreProfileTheme.accentPink,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                        itemCount: _addresses.length,
                        itemBuilder: (context, index) {
                          final a = _addresses[index];
                          final isSelected =
                              a.id.toString() == _selectedAddressId;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () async {
                              if (a.id.toString() == _selectedAddressId) return;
                              final proceed =
                                  await confirmLocationChangeAndClearCart(
                                context: context,
                                targetAddress: a,
                                targetPincode: a.pincode,
                                targetCity: a.city,
                              );
                              if (!proceed || !mounted) return;

                              await SelectedAddressStorage.instance.save(a);
                              if (!mounted) return;
                              setState(
                                  () => _selectedAddressId = a.id.toString());
                              ToastMessage.success(
                                context: this.context,
                                msg: 'Selected delivery address updated',
                              );
                            },
                            child: Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isSelected
                                      ? StoreProfileTheme.accentPink
                                      : StoreProfileTheme.border
                                          .withValues(alpha: 0.5),
                                  width: isSelected ? 1.4 : 1,
                                ),
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: isSelected
                                      ? StoreProfileTheme.lightPink
                                          .withValues(alpha: 0.15)
                                      : Colors.white,
                                ),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: isSelected
                                        ? StoreProfileTheme.accentPink
                                        : Colors.grey.shade300,
                                    child: isSelected
                                        ? const Icon(Icons.check,
                                            color: Colors.white, size: 16)
                                        : null,
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          a.addressType.isNotEmpty
                                              ? a.addressType
                                              : 'Address',
                                          style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.w600,
                                            color: isSelected
                                                ? StoreProfileTheme.accentPink
                                                : Colors.black87,
                                          ),
                                        ),
                                      ),
                                      if (isSelected)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: StoreProfileTheme.accentPink,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            'Selected',
                                            style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      a.displaySummary,
                                      style: GoogleFonts.poppins(
                                        fontSize: 13,
                                        color: StoreProfileTheme.textSecondary,
                                      ),
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: Icon(Icons.edit_outlined,
                                            color:
                                                StoreProfileTheme.accentPink),
                                        onPressed: () => _openEditAddress(a),
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.delete_outline,
                                            color: StoreProfileTheme.ctaAction),
                                        onPressed: () => _deleteAddress(a),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
      floatingActionButton: _userId != null && _userId!.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _openAddAddress,
              backgroundColor: StoreProfileTheme.accentPink,
              icon: const Icon(Icons.add, color: Colors.white),
              label: Text(
                AppLocalizations.of(context)!.addAddress,
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : null,
    );
  }
}

// ---------------------------------------------------------------------------
// Address Form
// ---------------------------------------------------------------------------

class AddressFormPage extends StatefulWidget {
  final String userId;
  final AddressModel? address;

  const AddressFormPage({
    super.key,
    required this.userId,
    this.address,
  });

  @override
  State<AddressFormPage> createState() => _AddressFormPageState();
}

class _AddressFormPageState extends State<AddressFormPage> {
  static const _tag = 'AddressFormPage';

  final _formKey = GlobalKey<FormState>();

  final _addressType = TextEditingController();
  final _addressLine1 = TextEditingController();
  final _addressLine2 = TextEditingController();
  final _landmark = TextEditingController();
  final _area = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _state = TextEditingController();
  final _pincode = TextEditingController();
  final _lon = TextEditingController();
  final _lan = TextEditingController();

  final _addressTypeFocus = FocusNode();
  final _addressLine1Focus = FocusNode();
  final _addressLine2Focus = FocusNode();
  final _landmarkFocus = FocusNode();
  final _areaFocus = FocusNode();
  final _cityFocus = FocusNode();
  final _districtFocus = FocusNode();
  final _stateFocus = FocusNode();
  final _pincodeFocus = FocusNode();

  bool _submitted = false;
  bool _saving = false;
  bool _loadingLocation = false;

  @override
  void initState() {
    super.initState();
    if (widget.address != null) {
      final a = widget.address!;
      _addressType.text = a.addressType;
      _addressLine1.text = a.addressLine1;
      _addressLine2.text = a.addressLine2;
      _landmark.text = a.landmark;
      _area.text = a.area;
      _city.text = a.city;
      _district.text = a.district;
      _state.text = a.state;
      _pincode.text = a.pincode;
      _lon.text = a.lon;
      _lan.text = a.lan;
    }
  }

  @override
  void dispose() {
    _addressType.dispose();
    _addressLine1.dispose();
    _addressLine2.dispose();
    _landmark.dispose();
    _area.dispose();
    _city.dispose();
    _district.dispose();
    _state.dispose();
    _pincode.dispose();
    _lon.dispose();
    _lan.dispose();
    _addressTypeFocus.dispose();
    _addressLine1Focus.dispose();
    _addressLine2Focus.dispose();
    _landmarkFocus.dispose();
    _areaFocus.dispose();
    _cityFocus.dispose();
    _districtFocus.dispose();
    _stateFocus.dispose();
    _pincodeFocus.dispose();
    super.dispose();
  }

  bool get _hasLocation {
    final lat = _lan.text.trim();
    final lng = _lon.text.trim();
    final latNum = double.tryParse(lat);
    final lngNum = double.tryParse(lng);
    return _validDeliveryCoordinates(latNum, lngNum);
  }

  // ---------------------------------------------------------------------------
  // Location
  // ---------------------------------------------------------------------------

  Future<void> _chooseOtherLocation() async {
    var coordinates = '';
    String? validationError;
    final selected = await showDialog<List<double>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, updateDialog) => AlertDialog(
          title: const Text('Set delivery pin'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Open Maps, find the delivery address and long-press the exact '
                  'entrance. Copy its latitude and longitude and paste them below. '
                  'You can also ask the recipient to send these coordinates.',
                ),
                TextButton.icon(
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Open address in Maps'),
                  onPressed: () async {
                    final address = [
                      _addressLine1.text,
                      _area.text,
                      _city.text,
                      _state.text,
                      _pincode.text,
                    ].where((part) => part.trim().isNotEmpty).join(', ');
                    final uri = Uri.https('www.google.com', '/maps/search/', {
                      'api': '1',
                      'query': address.isEmpty ? 'India' : address,
                    });
                    try {
                      final opened = await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                      if (!opened && dialogContext.mounted) {
                        updateDialog(
                            () => validationError = 'Could not open Maps.');
                      }
                    } catch (_) {
                      if (dialogContext.mounted) {
                        updateDialog(
                            () => validationError = 'Could not open Maps.');
                      }
                    }
                  },
                ),
                TextField(
                  onChanged: (value) => coordinates = value,
                  decoration: InputDecoration(
                    labelText: 'Latitude, longitude',
                    hintText: '18.5204, 73.8567',
                    errorText: validationError,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final parts = coordinates.trim().split(',');
                final lat =
                    parts.length == 2 ? double.tryParse(parts[0].trim()) : null;
                final lng =
                    parts.length == 2 ? double.tryParse(parts[1].trim()) : null;
                if (!_validDeliveryCoordinates(lat, lng)) {
                  updateDialog(() => validationError =
                      'Enter valid latitude, longitude coordinates.');
                  return;
                }
                Navigator.pop(dialogContext, <double>[lat!, lng!]);
              },
              child: const Text('Use delivery pin'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _lan.text = selected[0].toString();
      _lon.text = selected[1].toString();
    });
  }

  Future<void> _getCurrentLocation() async {
    AppLogger.d(_tag, 'Requesting current location');
    setState(() => _loadingLocation = true);
    try {
      // 1. Check permission status first (without requesting yet)
      var status = await Permission.location.status;

      if (status.isPermanentlyDenied) {
        AppLogger.w(_tag, 'Location permission permanently denied');
        // iOS: once denied, request() shows nothing. Must open Settings.
        // Android: same behavior after "Don't ask again".
        if (mounted) _showLocationSettingsDialog();
        setState(() => _loadingLocation = false);
        return;
      }

      if (!status.isGranted) {
        AppLogger.d(_tag, 'Location permission not granted, requesting');
        // First time or soft-denied — request permission
        status = await Permission.location.request();
      }

      if (!status.isGranted) {
        AppLogger.w(_tag, 'Location permission denied by user');
        // User denied (first time or soft-deny).
        // On iOS, once denied the permission moves to permanentlyDenied on
        // next check — show the settings dialog immediately so the user
        // knows how to fix it without needing a second attempt.
        if (mounted) _showLocationSettingsDialog();
        setState(() => _loadingLocation = false);
        return;
      }

      // Permission granted — check if location service is on
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          _showLocationServiceDialog();
        }
        setState(() => _loadingLocation = false);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );

      AppLogger.d(_tag,
          'Location captured: ${position.latitude}, ${position.longitude}');
      if (mounted) {
        setState(() {
          _lon.text = position.longitude.toString();
          _lan.text = position.latitude.toString();
        });
        ToastMessage.success(
            context: context, msg: 'GPS Location pinned successfully');
      }
    } catch (e, st) {
      AppLogger.e(_tag, 'getCurrentLocation failed', e, st);
      if (mounted) {
        ToastMessage.error(
            context: context, msg: 'Could not get location. Try again.');
      }
    } finally {
      if (mounted) setState(() => _loadingLocation = false);
    }
  }

  void _showLocationSettingsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location Permission Required'),
        content: const Text(
          'Location access has been denied. Please enable it in your device Settings to save an address.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              openAppSettings(); // permission_handler
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _showLocationServiceDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location Services Off'),
        content: const Text(
          'Your device location is turned off. Please enable it from Settings to auto-fill coordinates.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    if (_saving) return;

    AppLogger.d(_tag, 'Submitting address form');
    setState(() => _submitted = true);
    await Future.delayed(Duration.zero);
    if (!mounted) return;

    final isValid = _formKey.currentState?.validate() ?? false;
    AppLogger.d(_tag, 'Form validation result: $isValid');
    FocusScope.of(context).unfocus();

    if (!isValid) return;

    if (!_hasLocation) {
      AppLogger.w(_tag, 'Form submit prevented: location missing');
      ToastMessage.warning(
        context: context,
        msg: 'Please set a pin for the delivery address before saving.',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);

    final at = _addressType.text.trim();
    final a1 = _addressLine1.text.trim();
    final a2 = _addressLine2.text.trim(); // optional — sent as empty string
    final lm = _landmark.text.trim(); // optional — sent as empty string
    final ar = _area.text.trim();
    final ci = _city.text.trim();
    final di = _district.text.trim(); // optional — sent as empty string
    final st = _state.text.trim();
    final pi = _pincode.text.trim();
    final lon = _lon.text.trim();
    final lan = _lan.text.trim();
    AppLogger.d(_tag,
        'Address payload: type=$at, line1=$a1, city=$ci, state=$st, pincode=$pi, hasLocation=$_hasLocation');

    bool success;
    if (widget.address != null) {
      AppLogger.d(_tag, 'Updating existing address id=${widget.address!.id}');
      success = await updateAddress(
        id: widget.address!.id,
        addressType: at,
        addressLine1: a1,
        addressLine2: a2,
        landmark: lm,
        area: ar,
        city: ci,
        district: di,
        state: st,
        pincode: pi,
        lon: lon,
        lan: lan,
      );
    } else {
      AppLogger.d(_tag, 'Adding new address for userId=${widget.userId}');
      success = await addAddress(
        userID: widget.userId,
        addressType: at,
        addressLine1: a1,
        addressLine2: a2,
        landmark: lm,
        area: ar,
        city: ci,
        district: di,
        state: st,
        pincode: pi,
        lon: lon,
        lan: lan,
      );
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (success) {
      ToastMessage.success(
        context: context,
        msg: widget.address != null ? 'Address updated' : 'Address added',
      );
      Navigator.pop(context, true);
    } else {
      ToastMessage.error(
        context: context,
        msg: 'Something went wrong. Please try again.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.address != null;
    return Scaffold(
      backgroundColor: StoreProfileTheme.background,
      appBar: AppBar(
        backgroundColor: StoreProfileTheme.background,
        elevation: 0,
        title: Text(
          isEdit
              ? AppLocalizations.of(context)!.editAddress
              : AppLocalizations.of(context)!.addAddress,
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: StoreProfileTheme.accentPink,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: _submitted
            ? AutovalidateMode.always
            : AutovalidateMode.onUserInteraction,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
            // Required fields — red star in label
            _buildField(
              label: 'Address Type',
              hint: 'e.g. Home, Work, Other',
              controller: _addressType,
              isRequired: true,
              focusNode: _addressTypeFocus,
              nextFocus: _addressLine1Focus,
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Address Type is required';
                }
                if (v.trim().length < 2) {
                  return 'Address Type must be at least 2 characters';
                }
                return null;
              },
            ),
            _buildField(
              label: 'Address Line 1',
              hint: 'Building / Flat / Door No.',
              controller: _addressLine1,
              isRequired: true,
              focusNode: _addressLine1Focus,
              nextFocus: _addressLine2Focus,
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Address Line 1 is required';
                }
                if (v.trim().length < 3) return 'Please enter a valid address';
                return null;
              },
            ),
            // Optional fields — "(Optional)" in hint
            _buildField(
              label: 'Address Line 2',
              hint: 'Floor, Wing, Block (Optional)',
              controller: _addressLine2,
              focusNode: _addressLine2Focus,
              nextFocus: _landmarkFocus,
            ),
            _buildField(
              label: 'Landmark',
              hint: 'Near hospital, temple... (Optional)',
              controller: _landmark,
              focusNode: _landmarkFocus,
              nextFocus: _areaFocus,
            ),
            _buildField(
              label: 'Area',
              hint: 'Locality / Colony',
              controller: _area,
              isRequired: true,
              focusNode: _areaFocus,
              nextFocus: _cityFocus,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Area is required';
                if (v.trim().length < 2) return 'Please enter a valid area';
                return null;
              },
            ),
            _buildField(
              label: 'City',
              hint: 'City',
              controller: _city,
              isRequired: true,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]'))
              ],
              focusNode: _cityFocus,
              nextFocus: _districtFocus,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'City is required';
                if (v.trim().length < 2) {
                  return 'Please enter a valid city name';
                }
                return null;
              },
            ),
            _buildField(
              label: 'District',
              hint: 'District (Optional)',
              controller: _district,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]'))
              ],
              focusNode: _districtFocus,
              nextFocus: _stateFocus,
            ),
            _buildField(
              label: 'State',
              hint: 'State',
              controller: _state,
              isRequired: true,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]'))
              ],
              focusNode: _stateFocus,
              nextFocus: _pincodeFocus,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'State is required';
                if (v.trim().length < 2) {
                  return 'Please enter a valid state name';
                }
                return null;
              },
            ),
            _buildField(
              label: 'Pincode',
              hint: '6-digit pincode',
              controller: _pincode,
              isRequired: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              focusNode: _pincodeFocus,
              isLastField: true,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Pincode is required';
                if (v.trim().length != 6 ||
                    !RegExp(r'^\d{6}$').hasMatch(v.trim())) {
                  return 'Enter a valid 6-digit pincode';
                }
                if (v.trim().startsWith('0')) {
                  return 'Pincode cannot start with 0';
                }
                return null;
              },
            ),

            // Location section
            const SizedBox(height: 4),
            _LocationSection(
              latController: _lan,
              lngController: _lon,
              isLoading: _loadingLocation,
              showError: _submitted && !_hasLocation,
              onGetLocation: _getCurrentLocation,
              onChooseLocation: _chooseOtherLocation,
            ),

            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: StoreProfileTheme.accentPink,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        isEdit ? 'Update Address' : 'Save Address',
                        style: GoogleFonts.poppins(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildField({
    required String label,
    required String hint,
    required TextEditingController controller,
    bool isRequired = false,
    FocusNode? focusNode,
    FocusNode? nextFocus,
    TextInputType keyboardType = TextInputType.text,
    bool isLastField = false,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Label with red star for required fields
          RichText(
            text: TextSpan(
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: StoreProfileTheme.textPrimary,
              ),
              children: [
                TextSpan(text: label),
                if (isRequired)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(color: Colors.red),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            textCapitalization: TextCapitalization.words,
            textInputAction:
                isLastField ? TextInputAction.done : TextInputAction.next,
            onFieldSubmitted: (_) {
              if (isLastField) {
                FocusScope.of(context).unfocus();
              } else if (nextFocus != null) {
                FocusScope.of(context).requestFocus(nextFocus);
              }
            },
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: GoogleFonts.poppins(
                fontSize: 13,
                color: Colors.grey[400],
              ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: StoreProfileTheme.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    BorderSide(color: StoreProfileTheme.accentPink, width: 1.5),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red, width: 1.5),
              ),
            ),
            validator: (value) {
              final text = value?.trim() ?? '';

              if (isRequired && text.isEmpty) {
                return '$label is required';
              }

              if (validator != null) {
                return validator(text);
              }

              return null;
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Location section widget — extracted for clarity
// ---------------------------------------------------------------------------

class _LocationSection extends StatelessWidget {
  const _LocationSection({
    required this.latController,
    required this.lngController,
    required this.isLoading,
    required this.showError,
    required this.onGetLocation,
    required this.onChooseLocation,
  });

  final TextEditingController latController;
  final TextEditingController lngController;
  final bool isLoading;
  final bool showError;
  final VoidCallback onGetLocation;
  final VoidCallback onChooseLocation;

  @override
  Widget build(BuildContext context) {
    final lat = latController.text.trim();
    final lng = lngController.text.trim();
    final latNum = double.tryParse(lat);
    final lngNum = double.tryParse(lng);
    final hasLocation = _validDeliveryCoordinates(latNum, lngNum);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: StoreProfileTheme.textPrimary,
            ),
            children: const [
              TextSpan(text: 'Delivery Location Pin'),
              TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (hasLocation)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.shade300, width: 1),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle,
                    color: Color(0xFF2E7D32), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delivery Pin Set',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1B5E20),
                        ),
                      ),
                      Text(
                        'Confirm this pin matches the delivery address',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: const Color(0xFF2E7D32),
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: isLoading ? null : onGetLocation,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: isLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: StoreProfileTheme.accentPink,
                            ),
                          )
                        : Text(
                            'Use GPS',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: StoreProfileTheme.accentPink,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 48,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: isLoading ? null : onGetLocation,
                  icon: isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: StoreProfileTheme.accentPink,
                          ),
                        )
                      : const Icon(Icons.my_location),
                  label: Text(
                    isLoading
                        ? 'Detecting GPS location...'
                        : 'Capture Current GPS Location',
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: StoreProfileTheme.accentPink,
                    side: BorderSide(
                      color:
                          showError ? Colors.red : StoreProfileTheme.accentPink,
                      width: 1.2,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (showError)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          size: 14, color: Colors.red),
                      const SizedBox(width: 4),
                      Text(
                        'Set a pin for the delivery address',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        TextButton.icon(
          onPressed: isLoading ? null : onChooseLocation,
          icon: const Icon(Icons.edit_location_alt_outlined),
          label: const Text('Set pin for another location'),
        ),
      ],
    );
  }
}

bool _validDeliveryCoordinates(double? lat, double? lng) {
  return lat != null &&
      lng != null &&
      lat.isFinite &&
      lng.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180 &&
      !(lat == 0 && lng == 0);
}
