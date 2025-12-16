import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class MapWidget extends StatelessWidget {
  final LatLng center;
  final double zoom;
  final List<Marker> markers;
  final List<Polyline> polylines;
  final bool interactive;
  final Function(LatLng)? onTap;

  const MapWidget({
    Key? key,
    required this.center,
    this.zoom = 15.0,
    this.markers = const [],
    this.polylines = const [],
    this.interactive = true,
    this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      options: MapOptions(
        center: center,
        zoom: zoom,
        interactiveFlags: interactive
            ? InteractiveFlag.all
            : InteractiveFlag.none,
        onTap: onTap != null ? (_, latlng) => onTap!(latlng) : null,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
          subdomains: ['a', 'b', 'c'],
          userAgentPackageName: 'com.chomchom.app',

          tileBuilder: (context, tileWidget, tile) {
            return tileWidget ??
                Container(
                  color: Colors.grey[200],
                  child: const Center(
                    child: Icon(Icons.error_outline, color: Colors.grey),
                  ),
                );
          },
        ),

        PolylineLayer(polylines: polylines),
        MarkerLayer(markers: markers),
      ],
    );
  }
}
