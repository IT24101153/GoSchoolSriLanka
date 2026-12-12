import 'dart:convert';

import 'package:goschool_mobile/api.dart';

/// Stands in for the server: answers from [answers] and remembers what the app sent.
class FakeApi extends Api {
  FakeApi([this.answers = const {}]);

  /// Path without its query -> what the server would send back.
  final Map<String, Object?> answers;
  final sent = <String>[];

  // Through JSON and back, so the app sees the same types as from a real server.
  Object? _answer(String path) => jsonDecode(jsonEncode(answers[path.split('?').first] ?? {}));

  Future<dynamic> _record(String call, [Object? body, bool quiet = false]) async {
    sent.add(body == null ? call : '$call ${jsonEncode(body)}');
    if (!quiet) changes.value++;
    return _answer(call.split(' ').last);
  }

  @override
  Future<dynamic> get(String path) async => _answer(path);
  @override
  Future<dynamic> post(String path, [Object? body, bool quiet = false]) => _record('POST $path', body, quiet);
  @override
  Future<dynamic> put(String path, Object? body) => _record('PUT $path', body);
  @override
  Future<dynamic> delete(String path) => _record('DELETE $path');
}

final _now = DateTime.now();
String _ago(Duration d) => _now.subtract(d).toUtc().toIso8601String();
String _date(int days) => DateTime(_now.year, _now.month, _now.day + days).toIso8601String().substring(0, 10);

const driver = {
  'id': 2,
  'fullName': 'Chaminda Wickramasinghe',
  'phoneNumber': '0772222222',
  'whatsApp': '94772222222',
  'bank': {'bankName': 'Bank of Ceylon', 'bankBranch': 'Nugegoda', 'bankAccountNumber': '8001234567'},
};
const vehicle = {'id': 1, 'registrationNumber': 'WP NC-4821', 'capacity': 14, 'photoUrls': ['https://example.com/van.jpg'], 'approvalStatus': 'Active'};
const _stops = [
  {'id': 1, 'sequence': 1, 'school': 'Anula Vidyalaya', 'pickupAddress': 'High Level Road, Nugegoda', 'latitude': 6.8721, 'longitude': 79.889, 'arrivalTime': '06:45:00'},
  {'id': 2, 'sequence': 2, 'school': 'Visakha Vidyalaya', 'pickupAddress': 'Vajira Road, Colombo 04', 'latitude': 6.8935, 'longitude': 79.8553, 'arrivalTime': '07:20:00'},
  {'id': 3, 'sequence': 3, 'school': 'Royal College', 'pickupAddress': 'Reid Avenue, Colombo 07', 'latitude': 6.9049, 'longitude': 79.8612, 'arrivalTime': '07:35:00'},
];
const route = {'id': 1, 'name': 'Nugegoda to Colombo 07', 'pricePerDay': 800.0, 'pricePerMonth': 15000.0, 'pricingType': 'Monthly', 'stops': _stops};

/// A month's van fee, as the server works it out.
Map<String, Object?> fee(String status, {int? days, int monthsAgo = 1}) {
  final month = DateTime(_now.year, _now.month - monthsAgo);
  return {
    'year': month.year,
    'month': month.month,
    'amount': days == null ? 15000.0 : days * 800.0,
    'days': days,
    'dueOn': _date(status == 'Overdue' ? -4 : 6),
    'status': status,
    'daysOverdue': status == 'Overdue' ? 4 : null,
    'payment': null,
  };
}

Map<String, Object?> _student(int id, String name, String school) => {
      'id': id,
      'name': name,
      'school': school,
      'schoolAddress': 'Reid Avenue, Colombo 07',
      'schoolLatitude': 6.9049,
      'schoolLongitude': 79.8612,
      'primaryContactNumber': '0771111111',
      'emergencyContactNumber': '0112345678',
    };

Map<String, Object?> seat(int id, int student, String name, String status) => {
      'id': id,
      'status': status,
      'tripActive': id == 1,
      'myRating': id == 2 ? 4 : null,
      'student': {'id': student, 'name': name},
      'route': id == 2 ? {...route, 'pricingType': 'Daily'} : route,
      'stop': _stops[1],
      'vehicle': vehicle,
      'driver': driver,
      'paymentDay': status == 'Accepted' ? 5 : null,
      'fees': switch (id) {
        1 => [fee('Overdue')],
        2 => [fee('Due', days: 12), fee('Counting', days: 3, monthsAgo: 0)],
        _ => const [],
      },
    };

const _parent = {'id': 3, 'fullName': 'Nimali Perera', 'phoneNumber': '0771111111', 'whatsApp': '94771111111', 'homeAddress': '12 Galle Road, Colombo 03'};
Map<String, Object?> user(String role) => {
      'id': 3,
      'role': role,
      'fullName': role == 'Parent' ? 'Nimali Perera' : 'Chaminda Wickramasinghe',
      'email': 'nimali.perera@example.lk',
      'phoneNumber': '0771111111',
      'whatsAppNumber': null,
      'whatsApp': '94771111111',
      'status': 'Active',
      'emailVerified': false,
    };
const home = {'homeAddress': '12 Galle Road, Colombo 03', 'homeLatitude': 6.9271, 'homeLongitude': 79.8612};

Map<String, Object?> _payment(int id, int seat, String method, String status) => {
      'id': id,
      'applicationId': seat,
      'billingYear': _now.year,
      'billingMonth': _now.month,
      'amount': 15000.0,
      'method': method,
      'status': status,
      'slipImageUrl': method == 'Bank' ? 'https://example.com/slip.jpg' : null,
      'paidAt': null,
      'invoiceUrl': status == 'Completed' ? '/invoices/0123456789abcdef0123456789abcdef' : null,
    };

Map<String, Object?> _subscriptionPayment(int id, String status, int daysAgo) => {
      'id': id,
      'driverId': 2,
      'amount': 1500.0,
      'method': id == 1 ? 'Cash' : 'Bank',
      'status': status,
      'slipImageUrl': id == 1 ? null : 'https://example.com/receipt.jpg',
      'submittedAt': _ago(Duration(days: daysAgo)),
      'paidAt': status == 'Completed' ? _ago(Duration(days: daysAgo)) : null,
      'coversFrom': status == 'Completed' ? _date(-daysAgo) : null,
      'coversTo': status == 'Completed' ? _date(29 - daysAgo) : null,
      'invoiceUrl': status == 'Completed' ? '/invoices/$id' : null,
    };

/// What /driver/subscription sends: three days late, with a receipt waiting for the admin.
final subscriptionAnswer = <String, Object?>{
  'state': {'status': 'NotActive', 'paidUntil': _date(-4), 'daysOverdue': 3},
  'price': 1500.0,
  'bankDetails': 'Bank of Ceylon, Nugegoda\nGoSchool (Pvt) Ltd\n8001234567',
  'whatsApp': '94771234567',
  'waiting': _subscriptionPayment(3, 'Pending', 0),
  'payments': [_subscriptionPayment(2, 'Completed', 33), _subscriptionPayment(1, 'Completed', 63)],
};

Map<String, Object?> _ride(bool active, Map? lastEvent) => {
      'active': active,
      'latitude': active ? 6.89 : null,
      'longitude': active ? 79.87 : null,
      'updatedAt': active ? _ago(const Duration(seconds: 20)) : null,
      'stop': _stops[1],
      'lastEvent': lastEvent,
    };

/// A parent with a child at every stage, from "no van yet" to "in the van now".
Map<String, Object?> parentAnswers() => {
      '/auth/me': {'user': user('Parent'), 'vehicle': null, 'home': home},
      '/parent/students': [
        _student(1, 'Nethmi Perera', 'Visakha Vidyalaya'),
        _student(2, 'Kavindu Perera', 'Royal College'),
        _student(3, 'Sahan Perera', 'Ananda College'),
        _student(4, 'Sethmi Dewmini Wickramasinghe', 'Anula Vidyalaya'),
        _student(5, 'Dinuka Perera', 'D. S. Senanayake College'),
      ],
      '/parent/applications': [
        seat(1, 1, 'Nethmi Perera', 'Accepted'),
        seat(2, 2, 'Kavindu Perera', 'Accepted'),
        seat(3, 3, 'Sahan Perera', 'Pending'),
        seat(4, 4, 'Sethmi Dewmini Wickramasinghe', 'Declined'),
      ],
      '/parent/applications/1/tracking': _ride(true, {'type': 'PickedUp', 'at': _ago(const Duration(minutes: 6))}),
      '/parent/applications/2/tracking': _ride(false, {'type': 'DroppedOff', 'at': _ago(const Duration(hours: 1))}),
      '/parent/payments': [
        {'payment': _payment(2, 2, 'Bank', 'Pending'), 'student': 'Kavindu Perera', 'driver': 'Chaminda Wickramasinghe', 'route': 'Nugegoda to Colombo 07'},
        {
          'payment': {..._payment(1, 1, 'Cash', 'Completed'), 'billingYear': _now.year - 1},
          'student': 'Nethmi Perera',
          'driver': 'Chaminda Wickramasinghe',
          'route': 'Nugegoda to Colombo 07',
        },
      ],
      '/parent/drivers': [card, {...card, 'seatsAvailable': 0, 'rating': {'average': null, 'count': 0}}],
      '/parent/drivers/2/reviews': [
        {'id': 1, 'rating': 5, 'comment': 'Always on time and careful with the children.', 'createdAt': _ago(const Duration(days: 9)), 'parent': 'Nimali Perera', 'mine': true},
        {'id': 2, 'rating': 4, 'comment': null, 'createdAt': _ago(const Duration(days: 20)), 'parent': 'Ruwan Silva', 'mine': false},
      ],
      '/notifications': [
        {'id': 1, 'message': 'Nethmi Perera was picked up at 07:21.', 'createdAt': _ago(const Duration(minutes: 5)), 'isRead': false},
        {'id': 2, 'message': 'Reminder: LKR 15000 for Kavindu Perera on route Nugegoda to Colombo 07 was due on 5 Jan 2027.', 'createdAt': _ago(const Duration(days: 1)), 'isRead': true},
        {'id': 3, 'message': 'Seat request for Sethmi on route Colombo was declined.', 'createdAt': _ago(const Duration(days: 8)), 'isRead': true},
      ],
    };

const card = {
  'driver': driver,
  'vehicle': vehicle,
  'seatsAvailable': 3,
  'route': route,
  'distanceKm': 1.4,
  'rating': {'average': 4.8, 'count': 26},
};

/// A driver in the middle of a trip, with work waiting on every tab.
Map<String, Object?> driverAnswers({bool onTrip = true}) => {
      '/driver/me': {
        'user': user('Driver'),
        'vehicle': vehicle,
        'bank': onTrip ? driver['bank'] : {'bankName': null, 'bankBranch': null, 'bankAccountNumber': null},
        'acceptedSeats': 9,
        'pendingRequests': onTrip ? 2 : 0,
        'rating': {'average': 4.8, 'count': 26},
        'tripRouteId': onTrip ? 1 : null,
        'subscription': subscriptionAnswer['state'],
      },
      '/driver/subscription': subscriptionAnswer,
      '/driver/routes': [
        route,
        {...route, 'id': 2, 'name': 'Maharagama to Maradana', 'stops': const []},
      ],
      '/driver/applications': [
        for (final (i, status) in const ['Pending', 'Accepted', 'Accepted', 'Declined'].indexed)
          {
            'id': i + 1,
            'status': status,
            'student': _student(i + 1, const ['Sahan Silva', 'Nethmi Perera', 'Sethmi Dewmini Wickramasinghe', 'Dinuka Perera'][i], 'Visakha Vidyalaya'),
            'parent': _parent,
            'route': {'id': 1, 'name': 'Nugegoda to Colombo 07'},
            'stop': _stops[1],
          },
      ],
      '/driver/payments': {
        'year': _now.year,
        'month': _now.month,
        'items': [
          _item(1, 'Nethmi Perera', fee('Paid', monthsAgo: 0), _payment(1, 1, 'Cash', 'Completed')),
          _item(2, 'Sethmi Dewmini Wickramasinghe', fee('Waiting', monthsAgo: 0), _payment(2, 2, 'Bank', 'Pending')),
          _item(3, 'Kavindu Perera', fee('Overdue', days: 12), null),
          _item(4, 'Dinuka Perera', fee('Counting', days: 3, monthsAgo: 0), null),
        ],
      },
      '/driver/trip': {
        'routeId': onTrip ? 1 : null,
        'students': [
          for (final (i, event) in const [null, 'PickedUp', 'DroppedOff'].indexed)
            {
              'applicationId': i + 1,
              'student': const ['Sahan Silva', 'Sethmi Dewmini Wickramasinghe', 'Nethmi Perera'][i],
              'parentPhone': '0771111111',
              'parentWhatsApp': '94771111111',
              'lastEvent': event,
              'stop': _stops[i == 0 ? 0 : 1],
            },
        ],
      },
      '/notifications': [
        {'id': 1, 'message': 'New seat request for Sahan Silva at Royal College on route Nugegoda to Colombo 07.', 'createdAt': _ago(const Duration(minutes: 5)), 'isRead': false},
        {'id': 2, 'message': 'You received a new 5-star rating.', 'createdAt': _ago(const Duration(days: 1)), 'isRead': true},
        {'id': 3, 'message': 'Your GoSchool payment was approved. You are paid until 9 Jan 2027.', 'createdAt': _ago(const Duration(days: 2)), 'isRead': true},
        {'id': 4, 'message': 'Please pay your GoSchool subscription of LKR 1500.', 'createdAt': _ago(const Duration(days: 3)), 'isRead': true},
      ],
    };

/// One child on the driver's Payments tab; a fee with days is on a daily route.
Map<String, Object?> _item(int id, String student, Map<String, Object?> fee, Map<String, Object?>? payment) => {
      'applicationId': id,
      'student': student,
      'parent': _parent,
      'route': route['name'],
      'pricingType': fee['days'] == null ? 'Monthly' : 'Daily',
      'pricePerDay': 800.0,
      'paymentDay': 5 * id,
      'amountDue': fee['amount'],
      'fee': {...fee, 'payment': payment},
      'payment': payment,
    };
