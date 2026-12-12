export type UserRole = "Admin" | "Driver" | "Parent";
export type AccountStatus = "Pending" | "Active" | "Suspended" | "Rejected";

export interface User {
  id: number;
  role: UserRole;
  fullName: string;
  email: string;
  phoneNumber: string;
  whatsApp?: string; // digits ready for wa.me
  status: AccountStatus;
}

export interface Vehicle {
  id: number;
  registrationNumber: string;
  capacity: number;
  photoUrls: string[];
  approvalStatus: AccountStatus;
}

export interface VehicleRow extends Vehicle {
  driver: User;
}

export interface Stop {
  id: number;
  sequence: number;
  school: string;
  pickupAddress: string;
  latitude: number;
  longitude: number;
  arrivalTime: string;
}

export interface Route {
  id: number;
  name: string;
  pricePerDay: number;
  pricePerMonth: number;
  pricingType: "Monthly" | "Daily";
  stops: Stop[];
}

export interface RouteRow {
  driver: User;
  route: Route;
}

export interface StudentRow {
  id: number;
  name: string;
  school: string;
  schoolAddress: string;
  primaryContactNumber: string;
  emergencyContactNumber: string;
  parent: User;
  assignment: { routeId: number; route: string; driver: string; stop: string; arrivalTime: string } | null;
}

/** A driver's payment to GoSchool: one covers 30 days. */
export interface SubscriptionPayment {
  id: number;
  driverId: number;
  amount: number;
  method: "Cash" | "Bank";
  status: "Pending" | "Completed";
  slipImageUrl: string | null;
  submittedAt: string;
  paidAt: string | null;
  coversFrom: string | null;
  coversTo: string | null;
  invoiceUrl: string | null;
}

export interface SubscriptionState {
  status: "Active" | "NotActive" | "Suspended";
  paidUntil: string | null;
  daysOverdue: number | null;
}

export interface MemberRow {
  driver: User;
  state: SubscriptionState;
  waiting: SubscriptionPayment | null;
}

export interface Subscriptions {
  price: number;
  drivers: MemberRow[];
  payments: { payment: SubscriptionPayment; driver: User }[];
}

export interface Settings {
  subscriptionPrice: number;
  whatsAppNumber: string | null;
  bankDetails: string | null;
}

export interface Payment {
  id: number;
  applicationId: number;
  billingYear: number;
  billingMonth: number;
  amount: number;
  method: "Cash" | "Bank";
  status: "Pending" | "Completed";
  slipImageUrl: string | null;
  paidAt: string | null;
  invoiceUrl: string | null;
}

export interface PaymentRow {
  payment: Payment;
  student: string;
  parent: string;
  driver: string;
  route: string;
}

export interface DashboardSummary {
  activeDrivers: number;
  pendingDrivers: number;
  registeredParents: number;
  registeredStudents: number;
  totalVehicles: number;
  subscriptions: { active: number; notActive: number; suspended: number; waiting: number; revenue: number };
}

export interface DriverRow extends User {
  createdAt: string;
  vehicle: Vehicle | null;
}

export interface DriverDetail extends DriverRow {
  bank: { bankName: string | null; bankBranch: string | null; bankAccountNumber: string | null };
  routes: Route[];
  subscriptions: { state: SubscriptionState; payments: SubscriptionPayment[] };
  acceptedSeats: number;
  reviews: { id: number; rating: number; comment: string | null; createdAt: string; parent: string }[];
}
