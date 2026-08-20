const mongoose = require('mongoose');
const { MongoMemoryServer } = require('mongodb-memory-server');

// A throwaway in-memory MongoDB per test run — tests never touch the
// real Atlas cluster. JWT_SECRET/GOOGLE_WEB_CLIENT_ID etc. aren't loaded
// via dotenv here (app.js doesn't call dotenv.config() — only index.js
// does), so anything the app needs from process.env must be set before
// requiring app.js. connect() does that for the one thing tests need
// (JWT_SECRET, for authMiddleware/generateToken).
let mongoServer;

const connect = async () => {
  process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-jwt-secret';
  process.env.JWT_EXPIRES_IN = process.env.JWT_EXPIRES_IN || '7d';

  mongoServer = await MongoMemoryServer.create();
  await mongoose.connect(mongoServer.getUri());
};

const closeDatabase = async () => {
  await mongoose.connection.dropDatabase();
  await mongoose.connection.close();
  if (mongoServer) await mongoServer.stop();
};

const clearDatabase = async () => {
  const collections = mongoose.connection.collections;
  for (const key of Object.keys(collections)) {
    await collections[key].deleteMany({});
  }
};

module.exports = { connect, closeDatabase, clearDatabase };
