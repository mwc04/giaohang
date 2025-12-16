import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';
import '../models/address_model.dart';
import '../services/nominatim_service.dart';
import '../utils/location_utils.dart';
import 'package:latlong2/latlong.dart';

class HanoiAddressSearchField extends StatefulWidget {
  final TextEditingController controller;
  final String? labelText;
  final String? hintText;
  final ValueChanged<Address>? onAddressSelected;
  final bool showPopularPlaces;
  final bool showCurrentLocation;
  final bool enabled;

  const HanoiAddressSearchField({
    Key? key,
    required this.controller,
    this.labelText = 'Địa chỉ giao hàng',
    this.hintText = 'Nhập số nhà, đường, phường ở Hà Nội...',
    this.onAddressSelected,
    this.showPopularPlaces = true,
    this.showCurrentLocation = true,
    this.enabled = true,
  }) : super(key: key);

  @override
  _HanoiAddressSearchFieldState createState() =>
      _HanoiAddressSearchFieldState();
}

class _HanoiAddressSearchFieldState extends State<HanoiAddressSearchField> {
  final NominatimService _nominatimService = NominatimService();
  bool _isSearching = false;
  bool _isGettingCurrentLocation = false;
  final LatLng _restaurantLocation = LatLng(21.0722, 105.7736);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showPopularPlaces) ...[
          _buildPopularPlacesSection(),
          const SizedBox(height: 16),
        ],

        if (widget.showCurrentLocation) ...[
          _buildCurrentLocationButton(),
          const SizedBox(height: 12),
        ],

        TypeAheadField<Address>(
          controller: widget.controller,
          builder: (context, controller, focusNode) {
            return TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: widget.enabled,
              decoration: InputDecoration(
                labelText: widget.labelText,
                hintText: widget.hintText,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.search, color: Colors.blue),
                suffixIcon: _isSearching
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : widget.controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          widget.controller.clear();
                          if (widget.onAddressSelected != null) {
                            widget.onAddressSelected!(
                              Address(
                                displayName: '',
                                latitude: 0,
                                longitude: 0,
                                city: 'Hà Nội',
                                country: 'Việt Nam',
                              ),
                            );
                          }
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.grey[50],
              ),
            );
          },
          suggestionsCallback: (pattern) async {
            if (pattern.length < 2) return [];

            setState(() => _isSearching = true);
            try {
              final results = await _nominatimService.searchAddress(pattern);
              return results;
            } catch (e) {
              print('Search error: $e');
              return [];
            } finally {
              if (mounted) {
                setState(() => _isSearching = false);
              }
            }
          },
          itemBuilder: (context, address) {
            final isInHanoi = _nominatimService.isAddressInHanoi(address);
            final distance = _calculateDistance(address);
            final distanceText = LocationUtils.formatDistance(distance);

            return ListTile(
              leading: Icon(
                Icons.location_on,
                color: isInHanoi ? Colors.green : Colors.orange,
              ),
              title: Text(
                _getShortAddress(address),
                style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: isInHanoi ? Colors.black : Colors.grey,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${address.district ?? ''}, ${address.city ?? ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  if (!isInHanoi)
                    Text(
                      '⚠️ Ngoài khu vực Hà Nội',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              trailing: isInHanoi && distance > 0
                  ? Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        distanceText,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.green[700],
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  : null,
            );
          },
          onSelected: (address) {
            widget.controller.text = address.formattedAddress;
            widget.onAddressSelected?.call(address);

            final isInHanoi = _nominatimService.isAddressInHanoi(address);
            if (!isInHanoi) {
              _showSnackBar(
                context,
                '⚠️ Địa chỉ ngoài khu vực giao hàng Hà Nội',
                Colors.orange,
              );
            } else {
              _showSnackBar(context, '✅ Đã chọn địa chỉ', Colors.green);
            }
          },
          emptyBuilder: (context) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Icon(Icons.location_off, size: 40, color: Colors.grey[400]),
                const SizedBox(height: 8),
                Text(
                  'Không tìm thấy địa chỉ',
                  style: TextStyle(color: Colors.grey[600]),
                ),
                const SizedBox(height: 4),
                Text(
                  'Vui lòng thử với từ khóa khác',
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
          loadingBuilder: (context) => const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
          errorBuilder: (context, error) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Icon(Icons.error_outline, size: 40, color: Colors.red[400]),
                const SizedBox(height: 8),
                Text('Lỗi kết nối', style: TextStyle(color: Colors.red[600])),
                const SizedBox(height: 4),
                Text(
                  'Vui lòng kiểm tra kết nối mạng',
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPopularPlacesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Địa điểm phổ biến:',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: FutureBuilder<List<Address>>(
            future: Future.value(_nominatimService.getPopularHanoiLocations()),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final places = snapshot.data!.take(5).toList();
              return ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: places.length,
                itemBuilder: (context, index) {
                  final place = places[index];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        _getVeryShortAddress(place),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: false,
                      onSelected: (selected) {
                        widget.controller.text = place.formattedAddress;
                        widget.onAddressSelected?.call(place);
                        _showSnackBar(
                          context,
                          '✅ Đã chọn ${_getVeryShortAddress(place)}',
                          Colors.green,
                        );
                      },
                      avatar: const Icon(Icons.location_on, size: 14),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentLocationButton() {
    return InkWell(
      onTap: _isGettingCurrentLocation ? null : _getCurrentLocation,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.blue[50],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blue[100]!),
        ),
        // child: Row(
        //   mainAxisAlignment: MainAxisAlignment.center,
        //   children: [
        //     _isGettingCurrentLocation
        //         ? const SizedBox(
        //             width: 16,
        //             height: 16,
        //             child: CircularProgressIndicator(strokeWidth: 2),
        //           )
        //         : const Icon(Icons.my_location, size: 16, color: Colors.blue),
        //     const SizedBox(width: 8),
        //     Text(
        //       _isGettingCurrentLocation
        //           ? 'Đang lấy vị trí...'
        //           : 'Sử dụng vị trí hiện tại',
        //       style: TextStyle(
        //         color: Colors.blue[700],
        //         fontWeight: FontWeight.w500,
        //       ),
        //     ),
        //   ],
        // ),
      ),
    );
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isGettingCurrentLocation = true);

    try {
      // TODO: Cần tích hợp với LocationProvider để lấy vị trí hiện tại
      // Tạm thời dùng location mặc định
      final defaultLat = 21.0285;
      final defaultLng = 105.8542;

      final address = await _nominatimService.getAddressFromCoordinates(
        defaultLat,
        defaultLng,
      );

      widget.controller.text = address.formattedAddress;
      widget.onAddressSelected?.call(address);

      _showSnackBar(context, '✅ Đã lấy vị trí hiện tại', Colors.green);
    } catch (e) {
      _showSnackBar(context, '❌ Không thể lấy vị trí: $e', Colors.red);
    } finally {
      if (mounted) {
        setState(() => _isGettingCurrentLocation = false);
      }
    }
  }

  String _getShortAddress(Address address) {
    final parts = <String>[];
    if (address.houseNumber != null && address.houseNumber!.isNotEmpty) {
      parts.add(address.houseNumber!);
    }
    if (address.road != null && address.road!.isNotEmpty) {
      parts.add(address.road!);
    }
    if (address.ward != null && address.ward!.isNotEmpty) {
      parts.add(address.ward!);
    }
    return parts.isNotEmpty
        ? parts.join(', ')
        : address.displayName.split(',').first;
  }

  String _getVeryShortAddress(Address address) {
    if (address.road != null && address.road!.isNotEmpty) {
      return address.road!.split(' ').first;
    }
    return address.displayName.split(',').first;
  }

  double _calculateDistance(Address address) {
    final addressLocation = LatLng(address.latitude, address.longitude);
    return LocationUtils.calculateDistance(
      _restaurantLocation,
      addressLocation,
    );
  }

  void _showSnackBar(BuildContext context, String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// ============ ADDRESS DISPLAY WIDGET ============

class AddressDisplayWidget extends StatelessWidget {
  final Address address;
  final VoidCallback? onEdit;
  final bool showDistance;
  final bool showStatus;

  const AddressDisplayWidget({
    Key? key,
    required this.address,
    this.onEdit,
    this.showDistance = true,
    this.showStatus = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final nominatimService = NominatimService();
    final isInHanoi = nominatimService.isAddressInHanoi(address);
    final restaurantLocation = LatLng(21.0722, 105.7736);
    final addressLocation = LatLng(address.latitude, address.longitude);
    final distance = LocationUtils.calculateDistance(
      restaurantLocation,
      addressLocation,
    );
    final distanceText = LocationUtils.formatDistance(distance);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      color: isInHanoi ? Colors.green : Colors.orange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Địa chỉ giao hàng',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                if (onEdit != null)
                  TextButton(
                    onPressed: onEdit,
                    child: const Text(
                      'Thay đổi',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Địa chỉ chi tiết
            Text(
              address.formattedAddress,
              style: const TextStyle(fontSize: 14),
            ),

            const SizedBox(height: 8),

            // Thông tin bổ sung
            Row(
              children: [
                if (showDistance && distance > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green[50],
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.directions,
                          size: 12,
                          color: Colors.green[700],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          distanceText,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.green[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(width: 8),

                if (showStatus && isInHanoi)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blue[50],
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle,
                          size: 12,
                          color: Colors.blue[700],
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Hà Nội',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.blue,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                if (showStatus && !isInHanoi)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange[50],
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning,
                          size: 12,
                          color: Colors.orange[700],
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Ngoài Hà Nội',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.orange,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============ SIMPLE ADDRESS FIELD ============

class AddressPickerField extends StatelessWidget {
  final TextEditingController controller;
  final String? labelText;
  final String? hintText;
  final VoidCallback onPickLocation;
  final bool enabled;
  final bool showPickButton;

  const AddressPickerField({
    Key? key,
    required this.controller,
    this.labelText = 'Địa chỉ',
    this.hintText = 'Nhấn để chọn địa chỉ',
    required this.onPickLocation,
    this.enabled = true,
    this.showPickButton = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onPickLocation : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey[300]!),
          borderRadius: BorderRadius.circular(8),
          color: enabled ? Colors.white : Colors.grey[100],
        ),
        child: Row(
          children: [
            Icon(Icons.location_on, color: enabled ? Colors.blue : Colors.grey),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (labelText != null)
                    Text(
                      labelText!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    controller.text.isEmpty ? hintText ?? '' : controller.text,
                    style: TextStyle(
                      color: controller.text.isEmpty
                          ? Colors.grey[500]
                          : Colors.black,
                      fontSize: 14,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (showPickButton)
              Icon(
                Icons.arrow_forward_ios,
                size: 16,
                color: enabled ? Colors.grey[600] : Colors.grey[400],
              ),
          ],
        ),
      ),
    );
  }
}
