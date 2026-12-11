import 'package:latlong2/latlong.dart';

const contactEmail = 'slimedipz@gmail.com';

const defaultMapCenter = LatLng(14.5995, 120.9842);

const currency = '₱';

const hostId = 'host';

const galaStatuses = ['Planning', 'Upcoming', 'Done'];

String normalizeStatus(String? value) => switch (value) {
  'Planning' || 'Upcoming' || 'Done' => value!,
  'Confirmed' => 'Upcoming',
  'Completed' || 'Cancelled' => 'Done',
  _ => 'Planning',
};

const suggestedTags = [
  'Dinner',
  'Drinks',
  'Coffee',
  'Brunch',
  'Staycation',
  'Beach',
  'Hike',
  'Road trip',
  'Karaoke',
  'Movie night',
  'Shopping',
  'Party',
];
