import 'proposal.dart';

class Technician {
  final String id;
  final String name;
  final String title;

  final double rating;
  final int reviewsCount;

  final int? totalMissions;
  final double? yearsExperience;

  final String distance;
  final double proposedPrice;

  final String profileImageUrl;

  final bool isRecommended;

  final List<String> tags;

  final String about;

  final List<String> portfolioUrls;

  final String? availableDate;
  final String? availableFrom;
  final String? availableTo;

  Technician({
    required this.id,
    required this.name,
    required this.title,
    required this.rating,
    required this.reviewsCount,
    required this.totalMissions,
    required this.yearsExperience,
    required this.distance,
    required this.proposedPrice,
    required this.profileImageUrl,
    this.isRecommended = false,
    required this.tags,
    required this.about,
    required this.portfolioUrls,
    this.availableDate,
    this.availableFrom,
    this.availableTo,
  });

  // ─────────────────────────────────────────────
  // FROM JSON
  // ─────────────────────────────────────────────

  factory Technician.fromJson(Map<String, dynamic> json) {
    return Technician(
      id: json['id']?.toString() ?? '',

      name: json['name'] ?? '',

      title: json['title'] ?? '',

      rating: (json['rating'] ?? 0).toDouble(),

      reviewsCount: json['reviewsCount'] ?? 0,

      totalMissions: json['totalMissions'],

      yearsExperience:
          json['yearsExperience'] != null
              ? (json['yearsExperience'] as num).toDouble()
              : null,

      distance: json['distance'] ?? '',

      proposedPrice:
          (json['proposedPrice'] ?? 0).toDouble(),

      profileImageUrl: json['profileImageUrl'] ?? '',

      isRecommended:
          json['isRecommended'] ?? false,

      tags:
          (json['tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],

      about: json['about'] ?? '',

      portfolioUrls:
          (json['portfolioUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],

      availableDate: json['availableDate'],

      availableFrom: json['availableFrom'],

      availableTo: json['availableTo'],
    );
  }

  // ─────────────────────────────────────────────
  // TO JSON
  // ─────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'title': title,
      'rating': rating,
      'reviewsCount': reviewsCount,
      'totalMissions': totalMissions,
      'yearsExperience': yearsExperience,
      'distance': distance,
      'proposedPrice': proposedPrice,
      'profileImageUrl': profileImageUrl,
      'isRecommended': isRecommended,
      'tags': tags,
      'about': about,
      'portfolioUrls': portfolioUrls,
      'availableDate': availableDate,
      'availableFrom': availableFrom,
      'availableTo': availableTo,
    };
  }

  // ─────────────────────────────────────────────
  // FROM PROPOSAL
  // ─────────────────────────────────────────────

  factory Technician.fromProposal(Proposal p) {
    final profile = p.profile;

    final name =
        profile?.fullName.trim().isNotEmpty == true
            ? profile!.fullName.trim()
            : 'Técnico';

    final tags = <String>{
      if (profile?.specialistLevel
              ?.trim()
              .isNotEmpty ==
          true)
        profile!.specialistLevel!.trim(),

      ...?profile?.skills,
    }.toList();

    return Technician(
      id: p.technicianId,

      name: name,

      title:
          profile?.specialty
                      ?.trim()
                      .isNotEmpty ==
                  true
              ? profile!.specialty!.trim()
              : 'Profesional de Sercom',

      rating: profile?.ratingAvg ?? 0.0,

      reviewsCount:
          profile?.ratingCount ?? 0,

      totalMissions:
          profile?.completedMissions,

      yearsExperience:
          profile?.yearsExperience,

      distance:
          profile?.city.trim().isNotEmpty ==
                  true
              ? profile!.city.trim()
              : 'Ubicación no disponible',

      proposedPrice:
          p.price.toDouble(),

      profileImageUrl:
          profile?.avatarUrl ??
              'https://ui-avatars.com/api/?name=${Uri.encodeComponent(name)}&background=2563EB&color=fff',

      tags: tags,

      about:
          p.message.trim().isNotEmpty
              ? p.message.trim()
              : 'Sin descripción de la propuesta',

      portfolioUrls:
          profile?.portfolioUrls ??
              const [],

      availableDate:
          p.availableDate,

      availableFrom:
          p.availableFrom,

      availableTo:
          p.availableTo,
    );
  }
}