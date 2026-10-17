import 'package:flutter/material.dart';

/// Single service option under a specific business category.
class CategoryService {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final String? defaultPrice;
  final String? defaultDuration;

  const CategoryService({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    this.defaultPrice,
    this.defaultDuration,
  });
}

/// Single child business category under a top-level group.
class ChildCategory {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final List<CategoryService> services;

  const ChildCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    this.services = const [],
  });
}

/// Top-level category group representing a major service sector in GlamQ.
class CategoryGroup {
  final String id;
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final List<ChildCategory> categories;

  const CategoryGroup({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.categories,
  });
}

/// Central registry of the 4 top-level category groups and their complete service hierarchies:
///
/// Hierarchy:
/// Category Group → Category → Service
///
/// 1. Hair & Skin:
///    - Salon: Haircut & Styling, Hair Wash, Hair Colour, Hair Spa, Facial, Hair Treatment
///    - Barber: Men's Haircut, Beard Trim, Haircut & Beard, Shaving, Hair Styling
///    - Beauty Parlour: Facial, Threading, Waxing, Manicure, Pedicure, Makeup
///
/// 2. SPA:
///    - SPA: Full Body Massage, Deep Tissue Massage, Aromatherapy Massage, Ayurvedic Massage,
///           Hot Stone Massage, Head & Neck Massage, Foot Massage, Couple Massage
///
/// 3. Clothing:
///    - Boutique: Alterations, Custom Stitching, Blouse Stitching, Fitting Appointment, Consultation
///    - Dry Cleaner: Dry Cleaning, Wash & Iron, Steam Ironing, Express Cleaning, Delicate Garment Care
///
/// 4. Auto Care:
///    - Car & Bike Washing: Exterior Wash, Foam Wash, Interior Cleaning, Wash & Vacuum, Full Detailing
///    - Car & Bike Servicing: Oil Change, Full Vehicle Service, AC Service, Brake Inspection, General Inspection
///    - Car & Bike Repairing: Engine Diagnostics, Brake Repair, Battery & Electrical Check, Puncture Repair, General Repair Inspection
///    - Car & Bike Modification: Custom Wrap, Styling Consultation, Accessories Installation, Performance Upgrade Consultation, Custom Modification Consultation
class CategoryGroupData {
  CategoryGroupData._();

  static const List<CategoryGroup> allGroups = [
    // ==========================================
    // 1. HAIR & SKIN
    // ==========================================
    CategoryGroup(
      id: 'hair-skin',
      title: 'Hair & Skin',
      subtitle: 'Salon • Barber • Beauty Parlour',
      description: 'Grooming, hair styling, skin care, and beauty treatments',
      icon: Icons.face_retouching_natural_outlined,
      categories: [
        ChildCategory(
          id: 'salon',
          name: 'Salon',
          description: 'Hair styling, wash, facial treatments, and makeover services',
          icon: Icons.face_retouching_natural_outlined,
          services: [
            CategoryService(
              id: 'haircut-styling',
              name: 'Haircut & Styling',
              description: 'Professional hair cut, styling, and blow dry finish',
              icon: Icons.content_cut,
              defaultPrice: '₹450',
              defaultDuration: '40 mins',
            ),
            CategoryService(
              id: 'hair-wash',
              name: 'Hair Wash',
              description: 'Shampoo wash, deep conditioning, and volume blow dry',
              icon: Icons.water_drop_outlined,
              defaultPrice: '₹300',
              defaultDuration: '25 mins',
            ),
            CategoryService(
              id: 'hair-colour',
              name: 'Hair Colour',
              description: 'Global hair color, highlights, and root touch-up',
              icon: Icons.palette_outlined,
              defaultPrice: '₹1,200',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'hair-spa',
              name: 'Hair Spa',
              description: 'Intense nourishing cream bath and relaxing head massage',
              icon: Icons.spa_outlined,
              defaultPrice: '₹800',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'facial',
              name: 'Facial',
              description: 'Hydra-glow facial, skin cleansing, and rejuvenation',
              icon: Icons.face_outlined,
              defaultPrice: '₹850',
              defaultDuration: '50 mins',
            ),
            CategoryService(
              id: 'hair-treatment',
              name: 'Hair Treatment',
              description: 'Deep conditioning, keratin, and hair repair therapy',
              icon: Icons.auto_awesome_outlined,
              defaultPrice: '₹1,800',
              defaultDuration: '75 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'barber',
          name: 'Barber',
          description: 'Classic haircuts, beard sculpting, mustache grooming, and quick trims',
          icon: Icons.content_cut_outlined,
          services: [
            CategoryService(
              id: 'mens-haircut',
              name: 'Men\'s Haircut',
              description: 'Classic scissor cut or clipper fade with neck clean-up',
              icon: Icons.content_cut,
              defaultPrice: '₹200',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'beard-trim',
              name: 'Beard Trim',
              description: 'Beard shaping, razor line-up, and beard oil application',
              icon: Icons.face_retouching_natural,
              defaultPrice: '₹150',
              defaultDuration: '20 mins',
            ),
            CategoryService(
              id: 'haircut-beard',
              name: 'Haircut & Beard',
              description: 'Complete haircut and beard grooming combination',
              icon: Icons.content_cut_outlined,
              defaultPrice: '₹350',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'shaving',
              name: 'Shaving',
              description: 'Hot towel lather shave with soothing aftershave balm',
              icon: Icons.clean_hands_outlined,
              defaultPrice: '₹120',
              defaultDuration: '20 mins',
            ),
            CategoryService(
              id: 'hair-styling',
              name: 'Hair Styling',
              description: 'Pomade or matte clay styling with beard touch-up',
              icon: Icons.brush_outlined,
              defaultPrice: '₹180',
              defaultDuration: '20 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'beauty-parlour',
          name: 'Beauty Parlour',
          description: 'Skincare, bridal consultations, threading, waxing, and parlour care',
          icon: Icons.spa_outlined,
          services: [
            CategoryService(
              id: 'parlour-facial',
              name: 'Facial',
              description: 'Herbal glow, fruit cleansing, and skin brightening facial',
              icon: Icons.face_outlined,
              defaultPrice: '₹750',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'threading',
              name: 'Threading',
              description: 'Precision eyebrow shaping, upper lip, and chin threading',
              icon: Icons.straighten_outlined,
              defaultPrice: '₹80',
              defaultDuration: '15 mins',
            ),
            CategoryService(
              id: 'waxing',
              name: 'Waxing',
              description: 'Smooth honey or rica waxing for arms, legs, and underarms',
              icon: Icons.waves_outlined,
              defaultPrice: '₹600',
              defaultDuration: '40 mins',
            ),
            CategoryService(
              id: 'manicure',
              name: 'Manicure',
              description: 'Hand scrub, nail cuticle care, hand massage, and polish',
              icon: Icons.brush_outlined,
              defaultPrice: '₹400',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'pedicure',
              name: 'Pedicure',
              description: 'Warm foot soak, scrub, heel care, and soothing massage',
              icon: Icons.spa_outlined,
              defaultPrice: '₹500',
              defaultDuration: '40 mins',
            ),
            CategoryService(
              id: 'makeup',
              name: 'Makeup',
              description: 'Party, bridal, or occasion beauty and makeup styling',
              icon: Icons.auto_fix_high_outlined,
              defaultPrice: '₹1,500',
              defaultDuration: '60 mins',
            ),
          ],
        ),
      ],
    ),

    // ==========================================
    // 2. SPA (Directly below Hair & Skin, above Clothing)
    // ==========================================
    CategoryGroup(
      id: 'spa',
      title: 'SPA',
      subtitle: 'Massage, relaxation & wellness',
      description: 'Massage, relaxation, body therapies, and wellness treatments',
      icon: Icons.spa_outlined,
      categories: [
        ChildCategory(
          id: 'spa',
          name: 'SPA',
          description: 'Find nearby spas offering the treatment you need',
          icon: Icons.spa_outlined,
          services: [
            CategoryService(
              id: 'full-body-massage',
              name: 'Full Body Massage',
              description: 'Relaxation-focused full-body massage.',
              icon: Icons.self_improvement_outlined,
              defaultPrice: '₹1,500',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'deep-tissue-massage',
              name: 'Deep Tissue Massage',
              description: 'Focused massage for muscle tension.',
              icon: Icons.fitness_center_outlined,
              defaultPrice: '₹1,800',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'aromatherapy-massage',
              name: 'Aromatherapy Massage',
              description: 'Massage using aromatic oils.',
              icon: Icons.local_florist_outlined,
              defaultPrice: '₹1,650',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'ayurvedic-massage',
              name: 'Ayurvedic Massage',
              description: 'Traditional Ayurvedic massage treatments.',
              icon: Icons.spa_outlined,
              defaultPrice: '₹1,900',
              defaultDuration: '75 mins',
            ),
            CategoryService(
              id: 'hot-stone-massage',
              name: 'Hot Stone Massage',
              description: 'Massage using heated stones.',
              icon: Icons.fireplace_outlined,
              defaultPrice: '₹2,200',
              defaultDuration: '75 mins',
            ),
            CategoryService(
              id: 'head-neck-massage',
              name: 'Head & Neck Massage',
              description: 'Focused head, neck, and shoulder relaxation.',
              icon: Icons.accessibility_new_outlined,
              defaultPrice: '₹850',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'foot-massage',
              name: 'Foot Massage',
              description: 'Focused foot relaxation and massage.',
              icon: Icons.pan_tool_outlined,
              defaultPrice: '₹700',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'couple-massage',
              name: 'Couple Massage',
              description: 'A couple\'s massage experience where offered.',
              icon: Icons.favorite_border_outlined,
              defaultPrice: '₹3,200',
              defaultDuration: '60 mins',
            ),
          ],
        ),
      ],
    ),

    // ==========================================
    // 3. CLOTHING
    // ==========================================
    CategoryGroup(
      id: 'clothing',
      title: 'Clothing',
      subtitle: 'Boutique • Dry Cleaner',
      description: 'Custom tailoring, designer fittings, garment care, and steam dry cleaning',
      icon: Icons.checkroom_outlined,
      categories: [
        ChildCategory(
          id: 'boutique',
          name: 'Boutique',
          description: 'Custom tailoring, designer fittings, ethnic wear, and alterations',
          icon: Icons.checkroom_outlined,
          services: [
            CategoryService(
              id: 'alterations',
              name: 'Alterations',
              description: 'Waist, hem, sleeve alterations, and precision dress resizing',
              icon: Icons.content_cut_outlined,
              defaultPrice: '₹250',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'custom-stitching',
              name: 'Custom Stitching',
              description: 'Bespoke suit, kurta, traditional wear, and designer tailoring',
              icon: Icons.checkroom_outlined,
              defaultPrice: '₹1,500',
              defaultDuration: '3 days',
            ),
            CategoryService(
              id: 'blouse-stitching',
              name: 'Blouse Stitching',
              description: 'Designer blouse stitching with custom cuts and piping',
              icon: Icons.design_services_outlined,
              defaultPrice: '₹650',
              defaultDuration: '2 days',
            ),
            CategoryService(
              id: 'fitting-appointment',
              name: 'Fitting Appointment',
              description: 'Trial fitting session and silhouette adjustments for formal wear',
              icon: Icons.accessibility_new_outlined,
              defaultPrice: '₹400',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'consultation',
              name: 'Consultation',
              description: 'Fabric selection, design consultation, and personal styling',
              icon: Icons.lightbulb_outline,
              defaultPrice: '₹500',
              defaultDuration: '45 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'dry-cleaner',
          name: 'Dry Cleaner',
          description: 'Fabric cleaning, same-day steam press, stain removal, and garment care',
          icon: Icons.local_laundry_service_outlined,
          services: [
            CategoryService(
              id: 'dry-cleaning',
              name: 'Dry Cleaning',
              description: 'Eco-friendly solvent dry cleaning for suits, sarees, and jackets',
              icon: Icons.local_laundry_service_outlined,
              defaultPrice: '₹220',
              defaultDuration: '1 day',
            ),
            CategoryService(
              id: 'wash-iron',
              name: 'Wash & Iron',
              description: 'Everyday clothing machine wash, gentle tumble dry, and neat press',
              icon: Icons.dry_cleaning_outlined,
              defaultPrice: '₹150',
              defaultDuration: '1 day',
            ),
            CategoryService(
              id: 'steam-ironing',
              name: 'Steam Ironing',
              description: 'High-pressure crisp steam ironing for shirts and trousers',
              icon: Icons.iron_outlined,
              defaultPrice: '₹80',
              defaultDuration: 'Same-day',
            ),
            CategoryService(
              id: 'express-cleaning',
              name: 'Express Cleaning',
              description: 'Priority same-day dry cleaning and garment freshening',
              icon: Icons.bolt_outlined,
              defaultPrice: '₹350',
              defaultDuration: '4 hours',
            ),
            CategoryService(
              id: 'delicate-garment-care',
              name: 'Delicate Garment Care',
              description: 'Gentle hand care for silks, embroidered sarees, and heavy woolens',
              icon: Icons.sanitizer_outlined,
              defaultPrice: '₹450',
              defaultDuration: '2 days',
            ),
          ],
        ),
      ],
    ),

    // ==========================================
    // 4. AUTO CARE
    // ==========================================
    CategoryGroup(
      id: 'auto-care',
      title: 'Auto Care',
      subtitle: 'Wash • Service • Repair • Modify',
      description: 'Complete automobile care, washing, servicing, repairing, and custom modifications',
      icon: Icons.directions_car_outlined,
      categories: [
        ChildCategory(
          id: 'car-bike-washing',
          name: 'Car & Bike Washing',
          description: 'Exterior foam wash, interior vacuuming, deep detailing, and polish',
          icon: Icons.local_car_wash_outlined,
          services: [
            CategoryService(
              id: 'exterior-wash',
              name: 'Exterior Wash',
              description: 'High-pressure underbody and body wash with microfiber towel dry',
              icon: Icons.local_car_wash_outlined,
              defaultPrice: '₹250',
              defaultDuration: '20 mins',
            ),
            CategoryService(
              id: 'foam-wash',
              name: 'Foam Wash',
              description: 'Active snow foam soak, alloy wheel cleaning, and exterior shine',
              icon: Icons.wash_outlined,
              defaultPrice: '₹350',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'interior-cleaning',
              name: 'Interior Cleaning',
              description: 'Dashboard polish, deep upholstery shampoo, and AC vent sanitization',
              icon: Icons.airline_seat_recline_extra_outlined,
              defaultPrice: '₹700',
              defaultDuration: '50 mins',
            ),
            CategoryService(
              id: 'wash-vacuum',
              name: 'Wash & Vacuum',
              description: 'Complete foam exterior wash, footmat clean, and cabin vacuuming',
              icon: Icons.cleaning_services_outlined,
              defaultPrice: '₹450',
              defaultDuration: '40 mins',
            ),
            CategoryService(
              id: 'full-detailing',
              name: 'Full Detailing',
              description: 'Clay bar treatment, 3-step machine polish, wax coat, and engine dressing',
              icon: Icons.auto_awesome_outlined,
              defaultPrice: '₹1,200',
              defaultDuration: '75 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'car-bike-servicing',
          name: 'Car & Bike Servicing',
          description: 'Periodic maintenance, oil change, brake check, and full inspection',
          icon: Icons.build_circle_outlined,
          services: [
            CategoryService(
              id: 'oil-change',
              name: 'Oil Change',
              description: 'Synthetic engine oil drain and refill with genuine filter replacement',
              icon: Icons.oil_barrel_outlined,
              defaultPrice: '₹650',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'full-vehicle-service',
              name: 'Full Vehicle Service',
              description: 'Comprehensive periodic maintenance, fluid top-up, and tune-up',
              icon: Icons.build_circle_outlined,
              defaultPrice: '₹1,800',
              defaultDuration: '90 mins',
            ),
            CategoryService(
              id: 'ac-service',
              name: 'AC Service',
              description: 'AC gas recharge, cabin cooling coil check, and filter cleaning',
              icon: Icons.ac_unit_outlined,
              defaultPrice: '₹950',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'brake-inspection',
              name: 'Brake Inspection',
              description: 'Brake shoe/pad wear measurement, rotor inspection, and fluid bleed',
              icon: Icons.car_repair_outlined,
              defaultPrice: '₹400',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'general-inspection',
              name: 'General Inspection',
              description: '40-point safety check covering suspension, electricals, and tyres',
              icon: Icons.fact_check_outlined,
              defaultPrice: '₹500',
              defaultDuration: '40 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'car-bike-repairing',
          name: 'Car & Bike Repairing',
          description: 'Mechanical repairs, engine tuning, electrical diagnosis, and puncture fix',
          icon: Icons.handyman_outlined,
          services: [
            CategoryService(
              id: 'engine-diagnostics',
              name: 'Engine Diagnostics',
              description: 'Computerized OBD scanner error code diagnosis and health report',
              icon: Icons.analytics_outlined,
              defaultPrice: '₹500',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'brake-repair',
              name: 'Brake Repair',
              description: 'Brake pad replacement, calliper servicing, and disc resurfacing',
              icon: Icons.car_repair_outlined,
              defaultPrice: '₹750',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'battery-electrical',
              name: 'Battery & Electrical Check',
              description: 'Alternator diagnostic, battery jump/replacement, and fuse troubleshooting',
              icon: Icons.battery_charging_full_outlined,
              defaultPrice: '₹450',
              defaultDuration: '30 mins',
            ),
            CategoryService(
              id: 'puncture-repair',
              name: 'Puncture Repair',
              description: 'Tubeless puncture fix, air pressure check, and wheel balancing',
              icon: Icons.trip_origin_outlined,
              defaultPrice: '₹300',
              defaultDuration: '25 mins',
            ),
            CategoryService(
              id: 'general-repair-inspection',
              name: 'General Repair Inspection',
              description: 'Comprehensive mechanical fault inspection and repair estimate',
              icon: Icons.handyman_outlined,
              defaultPrice: '₹400',
              defaultDuration: '30 mins',
            ),
          ],
        ),
        ChildCategory(
          id: 'car-bike-modification',
          name: 'Car & Bike Modification',
          description: 'Custom wraps, performance upgrades, exhaust tuning, and styling',
          icon: Icons.tune_outlined,
          services: [
            CategoryService(
              id: 'custom-wrap',
              name: 'Custom Wrap',
              description: 'Full body vinyl color wrap, roof wrap, and paint protection film (PPF)',
              icon: Icons.palette_outlined,
              defaultPrice: '₹4,500',
              defaultDuration: '1 day',
            ),
            CategoryService(
              id: 'styling-consultation',
              name: 'Styling Consultation',
              description: 'Aesthetic styling, decal design, and accessories planning session',
              icon: Icons.lightbulb_outline,
              defaultPrice: '₹500',
              defaultDuration: '45 mins',
            ),
            CategoryService(
              id: 'accessories-installation',
              name: 'Accessories Installation',
              description: 'Audio system, dashcam, ambient lighting, and accessory fitting',
              icon: Icons.extension_outlined,
              defaultPrice: '₹1,200',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'performance-upgrade',
              name: 'Performance Upgrade Consultation',
              description: 'ECU tune advisory, cold air intake, and exhaust mapping consultation',
              icon: Icons.speed_outlined,
              defaultPrice: '₹1,500',
              defaultDuration: '60 mins',
            ),
            CategoryService(
              id: 'custom-modification-consultation',
              name: 'Custom Modification Consultation',
              description: 'Full vehicle custom build consultation and modification quote',
              icon: Icons.tune_outlined,
              defaultPrice: '₹1,000',
              defaultDuration: '60 mins',
            ),
          ],
        ),
      ],
    ),
  ];

  /// Find group by its unique ID.
  static CategoryGroup? findById(String id) {
    for (final group in allGroups) {
      if (group.id == id) return group;
    }
    return null;
  }

  /// Find group by its title.
  static CategoryGroup? findByTitle(String title) {
    for (final group in allGroups) {
      if (group.title.toLowerCase() == title.toLowerCase()) return group;
    }
    return null;
  }

  /// Find parent group that contains a given child category name or ID.
  static CategoryGroup? findGroupByChildCategory(String childCategoryNameOrId) {
    for (final group in allGroups) {
      for (final child in group.categories) {
        if (child.name.toLowerCase() == childCategoryNameOrId.toLowerCase() ||
            child.id.toLowerCase() == childCategoryNameOrId.toLowerCase()) {
          return group;
        }
      }
    }
    return null;
  }

  /// Find child category by ID or name across all groups.
  static ChildCategory? findChildCategory(String childCategoryNameOrId) {
    for (final group in allGroups) {
      for (final child in group.categories) {
        if (child.name.toLowerCase() == childCategoryNameOrId.toLowerCase() ||
            child.id.toLowerCase() == childCategoryNameOrId.toLowerCase()) {
          return child;
        }
      }
    }
    return null;
  }
}
