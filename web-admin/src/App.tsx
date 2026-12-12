import { Component, type ReactNode } from "react";
import { Navigate, Route, Routes, useLocation } from "react-router-dom";
import { Feedback } from "./components/Feedback";
import { Shell } from "./components/Shell";
import { NotFound, Problem } from "./components/ui";
// The pages share one download on purpose: they are small, and loading each on its own made a first visit slower.
import AccountPage from "./pages/AccountPage";
import DashboardPage from "./pages/DashboardPage";
import DriverDetailPage from "./pages/DriverDetailPage";
import DriversPage from "./pages/DriversPage";
import LoginPage from "./pages/LoginPage";
import PaymentsPage from "./pages/PaymentsPage";
import RoutesPage from "./pages/RoutesPage";
import StudentsPage from "./pages/StudentsPage";
import SubscriptionsPage from "./pages/SubscriptionsPage";
import UsersPage from "./pages/UsersPage";
import VehiclesPage from "./pages/VehiclesPage";

/** Says so when a page cannot be shown, where React would leave the whole screen blank. */
class Safely extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError = () => ({ failed: true });

  render() {
    if (!this.state.failed) return this.props.children;
    return <Problem error="This page could not be shown." retry={() => window.location.reload()} />;
  }
}

function AdminPages() {
  const { pathname } = useLocation();
  if (!localStorage.getItem("token")) return <Navigate to="/login" replace />;

  return (
    <Shell>
      <Safely key={pathname}>
        <Routes>
          <Route path="/" element={<DashboardPage />} />
          <Route path="/drivers" element={<DriversPage />} />
          <Route path="/drivers/:id" element={<DriverDetailPage />} />
          <Route path="/subscriptions" element={<SubscriptionsPage />} />
          <Route path="/vehicles" element={<VehiclesPage />} />
          <Route path="/students" element={<StudentsPage />} />
          <Route path="/routes" element={<RoutesPage />} />
          <Route path="/payments" element={<PaymentsPage />} />
          <Route path="/users" element={<UsersPage />} />
          <Route path="/account" element={<AccountPage />} />
          <Route path="*" element={<NotFound />} />
        </Routes>
      </Safely>
    </Shell>
  );
}

function App() {
  return (
    <>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/*" element={<AdminPages />} />
      </Routes>
      <Feedback />
    </>
  );
}

export default App;
