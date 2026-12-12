import { useEffect, useRef, type ReactNode } from "react";
import { Link, NavLink, useLocation, useNavigate, useNavigationType } from "react-router-dom";
import { api } from "../api/client";
import { forgetAll, useFetch } from "../api/useFetch";
import type { DashboardSummary, User } from "../types";
import { Icon } from "./Icon";
import type { IconName } from "./icons";

type Page = { to: string; label: string; icon: IconName };
type Group = { title?: string; pages: Page[] };

const home: Page = { to: "/", label: "Dashboard", icon: "dashboard" };
const drivers: Page = { to: "/drivers", label: "Drivers", icon: "driver" };
const subscriptions: Page = { to: "/subscriptions", label: "Subscriptions", icon: "bill" };
const payments: Page = { to: "/payments", label: "Payments", icon: "cash" };

const groups: Group[] = [
  { pages: [home] },
  {
    title: "Operations",
    pages: [
      drivers,
      { to: "/vehicles", label: "Vehicles", icon: "van" },
      { to: "/routes", label: "Routes", icon: "route" },
      { to: "/students", label: "Students", icon: "student" },
    ],
  },
  { title: "Money", pages: [subscriptions, payments] },
  {
    title: "Admin",
    pages: [
      { to: "/users", label: "User access", icon: "access" },
      { to: "/account", label: "My account", icon: "person" },
    ],
  },
];

// The pages an admin opens daily: one tap away on a phone. The rest are under "More".
const shortcuts = [home, drivers, subscriptions, payments];
const others = groups.flatMap((group) => group.pages).filter((page) => !shortcuts.includes(page));

export function Logo() {
  return (
    <Link to="/" className="logo">
      <span>
        <img src="/favicon.png" width={24} height={24} alt="" />
      </span>
      GoSchool
    </Link>
  );
}

export function Shell({ children }: { children: ReactNode }) {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const arrivedBy = useNavigationType();
  const lastPath = useRef(pathname);
  const main = useRef<HTMLElement>(null);
  const menu = useRef<HTMLDialogElement>(null);
  const admin = useFetch<{ user: User }>("/auth/me").data?.user;
  const waiting = useFetch<DashboardSummary>("/admin/dashboard").data?.pendingDrivers ?? 0;

  // A new page starts at its top, with the keyboard and screen reader there too. Going back keeps the old place,
  // and so does a filter, which only changes the end of the address.
  useEffect(() => {
    if (lastPath.current === pathname) return;
    lastPath.current = pathname;
    if (arrivedBy === "POP") return;
    window.scrollTo(0, 0);
    main.current?.focus({ preventScroll: true });
  }, [pathname, arrivedBy]);

  const underMore = others.some((page) => pathname.startsWith(page.to));

  function logout() {
    api.post("/auth/logout").catch(() => {}); // this browser is logged out even if the server cannot be reached
    localStorage.removeItem("token");
    forgetAll();
    navigate("/login");
  }

  const links = (label: string, groups: Group[]) => (
    <>
      <nav className="nav" aria-label={label}>
        {groups.map((group) => (
          <div key={group.pages[0].to}>
            {group.title && <p>{group.title}</p>}
            {group.pages.map((page) => (
              <NavLink key={page.to} to={page.to} end={page.to === "/"}>
                <Icon name={page.icon} /> {page.label}{" "}
                {page === drivers && waiting > 0 && (
                  <span className="count">
                    {waiting}
                    <span className="sr-only"> waiting for approval</span>
                  </span>
                )}
              </NavLink>
            ))}
          </div>
        ))}
      </nav>
      <div className="me">
        <span>{admin?.fullName}</span>
        <button type="button" onClick={logout}>
          <Icon name="logout" /> Log out
        </button>
      </div>
    </>
  );

  return (
    <div className="shell">
      <a className="skip" href="#main">
        Skip to the page
      </a>
      <header className="top">
        <Logo />
      </header>
      <aside className="side">
        <Logo />
        {links("All pages", groups)}
      </aside>

      <main id="main" ref={main} tabIndex={-1}>
        {children}
      </main>

      <nav className="bottom" aria-label="Main pages">
        {shortcuts.map((page) => (
          <NavLink key={page.to} to={page.to} end={page.to === "/"}>
            <span>
              <Icon name={page.icon} size={22} />
            </span>
            {page.label}
          </NavLink>
        ))}
        <button type="button" aria-current={underMore || undefined} onClick={() => menu.current!.showModal()}>
          <span>
            <Icon name="menu" size={22} />
          </span>
          More
        </button>
      </nav>
      <dialog ref={menu} className="sheet" aria-labelledby="more" closedby="any">
        <form method="dialog">
          <h2 id="more">More</h2>
          <button aria-label="Close">
            <Icon name="close" size={24} />
          </button>
        </form>
        <div onClick={() => menu.current!.close()}>{links("More pages", [{ pages: others }])}</div>
      </dialog>
    </div>
  );
}
