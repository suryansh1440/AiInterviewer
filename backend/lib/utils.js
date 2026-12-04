import jwt from "jsonwebtoken";

/**
 * Returns cookie attributes matching the active transport (HTTP vs HTTPS)
 * so cookies work on both plain-HTTP EC2/localhost and HTTPS deployments.
 */
export const getCookieOptions = () => {
    const isHttps =
        process.env.COOKIE_SECURE === "true" ||
        (process.env.FRONTEND_URL || "").startsWith("https://");

    return {
        httpOnly: true,
        sameSite: isHttps ? "none" : "lax",
        secure: isHttps,
        path: "/",
    };
};

export const generateToken = (userId, res) => {
    const token = jwt.sign({ userId }, process.env.JWT_SECRET, {
        expiresIn: "7d",
    });

    const cookieOptions = {
        ...getCookieOptions(),
        maxAge: 7 * 24 * 60 * 60 * 1000, // 7 days
    };

    res.cookie("jwt", token, cookieOptions);
    return token;
};
